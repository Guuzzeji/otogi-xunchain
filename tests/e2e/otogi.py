"""Drives the game tick by tick through src/harness.zig. Standard library only.

    with Game() as g:
        g.step(30)                 # 30 ticks, nothing held
        g.step(5, "start")         # 5 ticks holding Start
        hp = g.f32(0x13D8BA8)

Each run plays in logs/e2e/<name>: its own saves and log, never the player's.
"""
import atexit, os, shutil, socket, struct, subprocess, time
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
    def __init__(self, name="run", exe=None, saves=None, fast=True, show=False, wav=False, timeout=120, env=None):
        """Always silent. wav=True records what would have played to <dir>/audio.wav
        (48 kHz stereo, about 1,600 samples a tick from the first tick)."""
        self.dir = ROOT / "logs" / "e2e" / name
        self.dir.mkdir(parents=True, exist_ok=True)
        (self.dir / "logs").mkdir(exist_ok=True)
        self._link_game()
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
        if show:
            e["RECOMP_HARNESS_SHOW"] = "1"
        if wav:
            e["RECOMP_AUDIO_WAV"] = "audio.wav"
        e.update(env or {})
        with socket.create_server(("127.0.0.1", 0)) as srv:
            srv.settimeout(timeout)
            e["RECOMP_HARNESS"] = str(srv.getsockname()[1])
            self.proc = subprocess.Popen([str(exe)], cwd=self.dir, env=e)
            atexit.register(self.proc.kill)  # a hung game never sees the connection close
            try:
                self.sock, _ = srv.accept()
            except TimeoutError:
                self.proc.kill()
                raise GameDied(f"{exe} did not connect: a build without src/harness.zig? see {self.dir / 'otogi.log'}")
        self.sock.settimeout(timeout)
        self.ticks = 0
        try:
            if fast:
                self._ask("F", 1)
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
        out = struct.unpack(f"<{ticks}Q", self._ask("S", ticks, 0, pad_bytes(held), 8 * ticks))
        self.ticks += ticks
        return out

    def read(self, at, n):
        return self._ask("R", at, n, answer=n)

    def write(self, at, data):
        self._ask("W", at, len(data), data)

    def u32(self, at):
        return struct.unpack("<I", self.read(at, 4))[0]

    def f32(self, at):
        return struct.unpack("<f", self.read(at, 4))[0]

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
STAGE = 0x13DAC08  # story stage; the hub opens on it
EXIT = 0x1D80EC  # -1 while a stage runs; 1 asks to leave for the hub
HP, HP_MAX = 0x13D8BA8, 0x13D8BB0  # f32, u32
PLAYER = (0x13C91D0, 0x10800)  # the player object, HP and magic in it
EYE = (0x1386AB4, 12)  # the camera's position
# All the game's variables: player, enemies, world, menus. Left out: 0x13EB000, 0x13EC000
# and 0x1485000, whose pages hold five words from boot, which runs on the PC's clock.
STATE = ((0x1B0000, 0x123B000), (0x13ED000, 0x98000), (0x1486000, 0x4A000))

# Every level by the name the game's stage menu gives it (menu/message/us/name/stage.msg),
# in story order -> its id: the number in map/mNNN, and what STAGE holds.
LEVELS = {name: i for i, name in enumerate((
    "Bamboo Thicket", "Forbidden Mansion", "Mountain Gates", "Ancient Capital", "Palace of Gold",
    "A Clouded Moon", "Restless Sea", "Tower of Water", "Floating Tomb", "The Green Cave",
    "Spirit Wood", "Untamed Winds", "Valley of Flames", "Scarlet Path", "Sea of Fire",
    "A Chilled Moon", "Eternal Night", "Darkfire Cave", "Golem's Ravine", "Inner Sanctum",
    "Red Sea", "Lair of Fire", "Canyon of Death", "Forest of Wind", "Spirit Tower"))}
LEVELS |= {"Valley of Prayer": 185, "Sealed Palace": 25, "Ethereal Palace": 26, "In the Heavens": 27}


def enter_level(g, level, seed=1):
    """From boot through New Game (always Bamboo Thicket) and the hub into `level`; returns
    on its first live tick, the same one in every run, with rand() seeded there."""
    g.step(400)
    g.step(4, "start")
    _press_a_until_live(g, "Bamboo Thicket")
    if level != "Bamboo Thicket":
        g.step(60)
        g.write(STAGE, struct.pack("<I", LEVELS[level]))
        g.write(EXIT, struct.pack("<Iff", 1, 0, 0))  # and its fade timer, as cheats.warp
        _press_a_until_live(g, level)
    g.seed(seed)


def _press_a_until_live(g, what):
    end = g.ticks + 3600
    while g.ticks < end:
        for held in ["a"] * 4 + [""] * 26:
            g.step(1, held)
            if g.u32(HP_MAX) and g.u32(EXIT) == 0xFFFFFFFF:
                return
    raise GameDied(f"{what} did not start in 3600 ticks")
