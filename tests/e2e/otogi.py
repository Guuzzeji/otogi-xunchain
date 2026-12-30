"""Drives the game tick by tick through src/harness.zig. Standard library only.

    with Game() as g:
        g.step(30)                 # 30 ticks, nothing held
        g.step(5, "start")         # 5 ticks holding Start
        hp = g.f32(0x13D8BA8)

Each run plays in logs/e2e/<name>: its own saves and log, never the player's.
"""
import atexit, os, re, shutil, socket, struct, subprocess, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WINDOWS = os.name == "nt"

# XINPUT_GAMEPAD as a host pad gives it: digital bits, analog buttons, stick axes.
DIGITAL = dict(up=1, down=2, left=4, right=8, start=0x10, back=0x20, lthumb=0x40, rthumb=0x80)
ANALOG = dict(a=0, b=1, x=2, y=3, black=4, white=5, lt=6, rt=7)
STICK = dict(lleft=(0, -1), lright=(0, 1), ldown=(1, -1), lup=(1, 1), rleft=(2, -1), rright=(2, 1), rdown=(3, -1), rup=(3, 1))


def pad_bytes(held=""):
    """'a+lup' -> the 18 bytes of a pad holding A with the left stick up."""
    bits, analog, axes = 0, [0] * 8, [0] * 4
    for name in filter(None, held.split("+")):
        if name in DIGITAL:
            bits |= DIGITAL[name]
        elif name in ANALOG:
            analog[ANALOG[name]] = 255
        else:
            axis, sign = STICK[name]
            axes[axis] = 32767 * sign
    return struct.pack("<H8B4h", bits, *analog, *axes)


class GameDied(Exception):
    pass


class Game:
    def __init__(self, name="run", exe=None, saves=None, speed=0, show=False, pictures=True, wav=False, real=False, timeout=120, env=None):
        """Hidden unless show=True. speed: see speed(). pictures=False draws nothing, for
        gameplay checks: the fastest. Always silent. wav=True records what would have played to <dir>/audio.wav
        (48 kHz stereo, about 1,600 samples a tick from the first tick). real=True plays on the PC's clock with
        threads and locks as a player has them: for what only goes wrong in real time; two such runs differ."""
        self.dir = ROOT / "logs" / "e2e" / name
        self.dir.mkdir(parents=True, exist_ok=True)
        (self.dir / "logs").mkdir(exist_ok=True)
        self._link_game()
        shutil.copy(ROOT / "settings.ini", self.dir)  # F10 edits it; what is set below wins
        # Fresh saves every run, or a copy of `saves` (a folder like %LOCALAPPDATA%/Otogi).
        home = self.dir / "home"
        shutil.rmtree(home, ignore_errors=True)
        (home / "Otogi").mkdir(parents=True)
        for part in ("UDATA", "TDATA"):
            if saves and (Path(saves) / part).is_dir():
                shutil.copytree(Path(saves) / part, home / "Otogi" / part)
        exe = Path(exe or os.environ.get("OTOGI_EXE") or ROOT / "zig-out" / "bin" / ("otogi.exe" if WINDOWS else "otogi"))
        e = {k: v for k, v in os.environ.items() if not k.startswith("RECOMP_")}
        e.update(LOCALAPPDATA=str(home), XDG_DATA_HOME=str(home), RECOMP_FRAMERATE="30", RECOMP_VSYNC="0",
                 RECOMP_WINDOW="0", RECOMP_SCALE="1", RECOMP_NO_MOVIE="1")
        if real:
            # The sound card runs, at its real pace, and nobody hears it: XAudio2 muted, or SDL's driver to nowhere.
            e |= {"RECOMP_HARNESS_REAL": "1", "RECOMP_AUDIO_MUTE": "1", "SDL_AUDIO_DRIVER": "dummy"}
            speed = 1
        if show:
            e["RECOMP_HARNESS_SHOW"] = "1"
        if not pictures:
            e["RECOMP_HARNESS_BLIND"] = "1"
        if wav:
            e["RECOMP_AUDIO_WAV"] = "audio.wav"
        e.update(env or {})
        e = {k: v for k, v in e.items() if v is not None}  # env={"RECOMP_NO_MOVIE": None} plays them
        with socket.create_server(("127.0.0.1", 0)) as srv:
            srv.settimeout(timeout)
            e["RECOMP_HARNESS"] = str(srv.getsockname()[1])
            # Its output is in otogi.log. Not on our stdout: the MCP server talks over that.
            self.proc = subprocess.Popen([str(exe)], cwd=self.dir, env=e, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            atexit.register(self.proc.kill)  # a hung game never sees the connection close
            try:
                self.sock, _ = srv.accept()
            except TimeoutError:
                self.proc.kill()
                raise GameDied(f"{exe} did not connect: a build without src/harness.zig? see {self.dir / 'otogi.log'}")
        self.hz = max(30, int(float(e.get("RECOMP_LOGIC_FPS", 30))))  # ticks a second (settings.ini logic_fps)
        self.timeout, self.tick_s, self.pictures = timeout, 0, pictures
        self.sock.settimeout(timeout)
        self.held = {}  # address -> bytes, written before every tick (world.hold)
        self.ticks, self.touched = 0, False  # touched: one of our menus may have been opened since the last step
        try:
            self.speed(speed)
        except GameDied:
            self.proc.kill()
            raise

    def _link_game(self):
        link, target = self.dir / "game", ROOT / "game"
        if (link / "default.xbe").exists():
            return
        if WINDOWS:
            import _winapi
            _winapi.CreateJunction(str(target), str(link))
        else:
            link.symlink_to(target)

    def _recv(self, n):
        out = bytearray()
        while len(out) < n:
            try:
                got = self.sock.recv(n - len(out))
            except TimeoutError:
                raise GameDied(f"no answer at tick {self.ticks}: hung? see {self.dir / 'otogi.log'}")
            except ConnectionError:
                got = b""
            if not got:
                raise GameDied(f"the game ended at tick {self.ticks}; see {self.dir / 'otogi.log'}")
            out += got
        return bytes(out)

    def _ask(self, op, a=0, b=0, data=b"", answer=1):
        self.sock.sendall(struct.pack("<cII", op.encode(), a, b) + data)
        return self._recv(answer)

    def step(self, ticks=1, held=""):
        """Run `ticks` game ticks holding `held`; the state hash after each."""
        if self.touched and "\n0\tpage\t" in "\n" + self.menus():
            raise ValueError("F10 is open and holds the game: close it first (esc)")
        self.touched = False
        if self.held:  # one at a time, each with these written again before it
            out = ()
            held_now, self.held = self.held, {}
            try:
                for _ in range(ticks):
                    for at, data in held_now.items():
                        self.write(at, data)
                    out += self.step(1, held)
            finally:
                self.held = held_now
            return out
        self.sock.settimeout(self.timeout + ticks * self.tick_s)
        out = struct.unpack(f"<{ticks}Q", self._ask("S", ticks, 0, pad_bytes(held), 8 * ticks))
        self.ticks += ticks
        return out

    def rate(self, hz):
        """Ticks a second from now on, as logic_fps sets them from the start. The player's own
        speeds were read when the level loaded and stay as they were: for comparing the rest."""
        self._ask("T", hz)
        self.hz = hz

    def at30(self, ticks):
        """How many ticks last as long as `ticks` do at the game's own 30 a second."""
        return max(1, round(ticks * self.hz / 30))

    def held_frame(self):
        """With F10 just opened: the one frame the game still hands over, at which a player's game and its sound
        stop. Another would wait until F10 is closed."""
        self._ask("S", 1, 0, pad_bytes(), 8)
        self.ticks += 1

    def run_until(self, when, ticks=600, held=""):
        """Step until when(self) is true, `ticks` at most; how many it took."""
        for n in range(ticks + 1):
            if when(self):
                return n
            self.step(1, held)
        raise GameDied(f"waited {ticks} ticks, until tick {self.ticks}; see {self.dir / 'otogi.log'}")

    def speed(self, times):
        """1 is the game's own speed, 1/4 slow motion, 0 as fast as it runs. The game
        plays the same at any speed: only the wait between ticks changes."""
        self.tick_s = 1 / self.hz / times if times else 0
        self._ask("F", round(1e6 * self.tick_s))

    def record(self, ticks, held="", per_tick=1, every=1):
        """step() that also takes `per_tick` (1 to 8) pictures of each tick, or of one tick in
        `every` -> their files in order. The last of a tick is the game's own; those before it are blended from the
        tick before, as the in-between frames of a high frame rate are."""
        for f in (self.dir / "logs").glob("shot_*.bmp"):
            f.unlink()
        for _ in range(ticks // every):
            if every > 1:
                self.step(every - 1, held)
            self._ask("C", per_tick)
            self.step(ticks if every == 1 else 1, held)
            self._ask("C", 0)
            if every == 1:
                break
        return sorted((self.dir / "logs").glob("shot_*.bmp"), key=lambda f: [int(n) for n in re.findall(r"\d+", f.name)])

    def screenshot(self, path):
        """Runs one tick and saves its picture as a PNG."""
        return strip(self.record(1), path, cols=1, shrink=1, label=False)

    def metrics(self):
        """What the last frame cost on this PC. shown: pictures shown so far, those between two ticks too."""
        return dict(zip(("game_ms", "render_ms", "draws", "uploads", "shown"), struct.unpack("<ffIII", self._ask("M", answer=20))))

    def state(self):
        return dict(tick=self.ticks, level=next((n for n, i in LEVELS.items() if i == self.u32(LEVEL)), None),
                    live=live(self), hp=self.f32(HP), hp_max=self.u32(HP_MAX), camera=[round(v, 1) for v in struct.unpack("<3f", self.read(*EYE))])

    def read(self, at, n):
        return self._ask("R", at, n, answer=n)

    def write(self, at, data):
        self._ask("W", at, len(data), data)

    def u32(self, at):
        return struct.unpack("<I", self.read(at, 4))[0]

    def f32(self, at):
        return struct.unpack("<f", self.read(at, 4))[0]

    def drawn_by(self):
        """(the address that asked for this frame, the stack pointer there). The first tells the
        screen: each menu draws its frames in a loop of its own, its variables on the stack."""
        return struct.unpack("<II", self._ask("E", answer=8))

    def key(self, scancode, down):
        """A key of the keyboard, as SDL numbers them (menus.KEYS). The game's keyboard
        controls play until step() is given a button."""
        self._drawn("K", scancode, down)

    def click(self, x, y):
        """The left mouse button, at a point of the window: for our own menus."""
        self._drawn("Y", x, y)

    def focus(self, on):
        """The window loses or gets the keyboard, as when the player looks at another one."""
        self._drawn("L", on)

    def slow_pass(self, ms):
        """The next picture between two ticks takes this much longer to draw, as when a shader compiles."""
        self._ask("D", ms)

    def menu_pad(self, held=""):
        """What a plugged-in pad reads, for our own menus only."""
        self._drawn("G", data=pad_bytes(held))

    def menus(self, picture=False):
        """What our own menus show (menus.ours). picture=True also writes <dir>/logs/menu.bmp."""
        n, = struct.unpack("<I", self._drawn("U", picture, answer=4))
        return self._recv(n).decode()

    def _drawn(self, op, *a, **kw):
        if not self.pictures:
            raise ValueError("the keyboard, the mouse and our menus need pictures=True")
        self.touched = True
        return self._ask(op, *a, **kw)

    def cull_fov(self, radians=0):
        """How high the game takes the view to be when it leaves out what is beside it; 0: as always. The picture
        itself does not change its angle. 2.9 leaves nothing out."""
        self._ask("V", round(radians * 1000))

    def pages(self):
        """A hash of each 4 KB page of guest RAM."""
        return struct.unpack("<16384Q", self._ask("P", answer=16384 * 8))

    def hash(self, *ranges):
        """What step() hashes: (address, length) pairs."""
        self._ask("H")
        for at, n in ranges:
            self._ask("H", at, n)

    def seed(self, n):
        self._ask("N", n)

    def close(self):
        self.sock.close()
        try:
            self.proc.wait(3)
        except subprocess.TimeoutExpired:
            self.proc.kill()
            self.proc.wait()

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()


# Guest addresses (src/cheats.zig, docs/notes/ui/cheats-and-addresses.md).
STAGE = 0x13DAC08  # story stage; the hub opens on it. A cleared stage played again leaves it
LEVEL = 0x2F5788  # the level that is loaded, or was last
EXIT = 0x1D80EC  # -1 while a stage runs; 1 asks to leave for the hub
HP, HP_MAX = 0x13D8BA8, 0x13D8BB0  # f32, u32
PLAYER = (0x13C91D0, 0x10800)  # the player object, HP and magic in it
POS = 0x13C9210  # the player's x, y (up), z: 3 f32
ACTION = 0x13D3518  # 0 standing, 8 a light attack
SCENES = 0x1121394, 0x1386AB0  # u8: either is 1 while a scene plays and the player has no control
EYE = (0x1386AB4, 12)  # the camera's position
# All the game's variables: player, enemies, world, menus. Left out: 0x13EB000, 0x13EC000
# and 0x1485000, whose pages hold five words from boot, which runs on the PC's clock.
STATE = ((0x1B0000, 0x123B000), (0x13ED000, 0x98000), (0x1486000, 0x4A000))

# Every level by the name the game's stage menu gives it (menu/message/us/name/stage.msg),
# in story order -> its id: the number in map/mNNN, and what STAGE and LEVEL hold.
LEVELS = {name: i for i, name in enumerate((
    "Bamboo Thicket", "Forbidden Mansion", "Mountain Gates", "Ancient Capital", "Palace of Gold",
    "A Clouded Moon", "Restless Sea", "Tower of Water", "Floating Tomb", "The Green Cave",
    "Spirit Wood", "Untamed Winds", "Valley of Flames", "Scarlet Path", "Sea of Fire",
    "A Chilled Moon", "Eternal Night", "Darkfire Cave", "Golem's Ravine", "Inner Sanctum",
    "Red Sea", "Lair of Fire", "Canyon of Death", "Forest of Wind", "Spirit Tower"))}
LEVELS |= {"Valley of Prayer": 185, "Sealed Palace": 25, "Ethereal Palace": 26, "In the Heavens": 27}


def live(g):
    """In a level, with the player in it."""
    return g.u32(HP_MAX) != 0 and g.u32(EXIT) == 0xFFFFFFFF


def position(g):
    return struct.unpack("<3f", g.read(POS, 12))


ENEMIES = 0x13BFE90  # the first enemy object; the next is at +0x138


def enemies(g):
    """The level's enemy objects, in the game's order. id: the object's address, the same while it lives.
    age: updates since it appeared (whole ticks); angle in radians."""
    out, at = [], g.u32(ENEMIES)
    while 0x10000 < at < 0x4000000 and len(out) < 256:
        d = g.read(at, 0x210)
        f = lambda o, n=1: struct.unpack_from(f"<{n}f", d, o)
        u = lambda o: struct.unpack_from("<I", d, o)[0]
        out.append(dict(id=at, type=u(0), hp=struct.unpack_from("<i", d, 8)[0], position=f(0x1F0, 3), angle=f(0x200)[0], state=d[0x129],
                        state_time=f(0xCC)[0], age=u(0xD0), fall=f(0xF4)[0]))
        at = u(0x138)
    return out


def in_scene(g):
    """An opening or story scene is playing."""
    return any(g.read(at, 1) != b"\0" for at in SCENES)


def take_control(g):
    """From a level's first live tick: skip its opening scenes, then push the stick until
    the player walks. Leaves them standing."""
    end, walked, at = g.ticks + g.at30(1800), 0, position(g)
    while walked < 1000:
        if g.ticks >= end:
            raise GameDied(f"the player did not get to walk in 1800 ticks, until tick {g.ticks}")
        if in_scene(g):  # Start skips it, some only after a while
            g.step(1, "start" if g.ticks % g.hz < g.at30(4) else "")
            walked = 0
        else:
            g.step(1, "lup")
        was, at = at, position(g)
        moved = abs(at[0] - was[0]) + abs(at[2] - was[2])
        walked = walked + moved if moved < 1000 else 0  # further: put there, not walked
    g.step(g.at30(60))


def enter_level(g, level, seed=1):
    """From boot through New Game (always Bamboo Thicket) and the hub into `level`; returns
    on its first live tick, the same one in every run, with rand() seeded there."""
    g.step(g.at30(400))
    g.step(g.at30(4), "start")
    _press_a_until_live(g, "Bamboo Thicket")
    if level != "Bamboo Thicket":
        g.step(g.at30(60))
        g.write(STAGE, struct.pack("<I", LEVELS[level]))
        g.write(EXIT, struct.pack("<Iff", 1, 0, 0))  # and its fade timer, as cheats.warp
        _press_a_until_live(g, level)
    g.seed(seed)


def _press_a_until_live(g, what):
    end = g.ticks + g.at30(3600)
    while g.ticks < end:
        for held in ["a"] * g.at30(4) + [""] * g.at30(26):
            g.step(1, held)
            if live(g):
                return
    raise GameDied(f"{what} did not start in 3600 ticks")


# 3x5 digits, a row of 3 bits each, for the labels of strip().
DIGITS = dict(zip("0123456789.", (0o75557, 0o26227, 0o71747, 0o71717, 0o55711, 0o74717, 0o74757, 0o71111, 0o75757, 0o75717, 0o00002)))


def strip(shots, path, cols=8, shrink=3, label=True):
    """record()'s pictures side by side in one PNG, 1/shrink of their size. Labels: "812"
    in green is tick 812 as the game drew it, "812.3" in red its 3rd blended picture."""
    if not shots:
        raise ValueError("no pictures")
    tiles = []
    for f in shots:
        d = f.read_bytes()
        w, h = struct.unpack_from("<ii", d, 18)
        tw, th = w // shrink, h // shrink
        rows = []
        for y in range(th):  # BGRA, bottom row first
            src = d[54 + (h - 1 - y * shrink) * w * 4:][:w * 4]
            row = bytearray(tw * 3)
            for c in range(3):
                row[c::3] = src[2 - c::4 * shrink][:tw]
            rows.append(row)
        if label:
            tick, i, n = re.findall(r"\d+", f.name)
            color = b"\x40\xff\x40" if i == n else b"\xff\x50\x50"
            for k, ch in enumerate(tick if i == n else f"{tick}.{i}"):
                for y in range(14):
                    for x in range(8):
                        on = 2 <= y < 12 and x >= 2 and DIGITS[ch] >> (14 - (y - 2) // 2 * 3 - (x - 2) // 2) & 1
                        if (k * 8 + x) < tw:
                            rows[y][(k * 8 + x) * 3:(k * 8 + x) * 3 + 3] = color if on else b"\0\0\0"
        tiles.append(rows)
    cols = min(cols, len(tiles))
    blank = [bytes(tw * 3)] * th
    raw = bytearray()
    for r in range(0, len(tiles), cols):
        line = tiles[r:r + cols] + [blank] * (cols - len(tiles[r:r + cols]))
        for y in range(th):
            raw += b"\0" + b"".join(t[y] for t in line)

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    size = struct.pack(">IIBBBBB", tw * cols, len(raw) // (tw * cols * 3 + 1), 8, 2, 0, 0, 0)
    path = Path(path)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", size) + chunk(b"IDAT", zlib.compress(raw, 3)) + chunk(b"IEND", b""))
    return path
