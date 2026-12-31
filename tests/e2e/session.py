"""A game an agent (mcp_server.py) or a saved scenario plays: every step is kept, so it can
be played again to any tick, and saved as a test. Standard library only."""
import operator, os, re, shutil, struct, subprocess, zlib
from pathlib import Path
import menus, world
from otogi import ACTION, LEVELS, ROOT, STATE, STICK, DIGITAL, ANALOG, WINDOWS, Game, enter_level, in_scene, position, strip, take_control

BUILD = "logs/e2e/build"
RAM = 64 << 20
KINDS = dict(u8="B", u16="H", u32="I", i32="i", f32="f")
OPS = {"==": operator.eq, "!=": operator.ne, "<=": operator.le, ">=": operator.ge, "<": operator.lt, ">": operator.gt}
MAX_TICKS = 9000  # five minutes of play
CLIP_SECONDS, CLIP_MB = 30, 10  # GitHub takes no bigger video on a free account


def settings_env(settings):
    """{'widescreen': 0} -> RECOMP_WIDESCREEN=0. Only what settings.ini lists."""
    known = set(re.findall(r"^\s*[#;]?\s*(\w+)\s*=", (ROOT / "settings.ini").read_text(encoding="utf-8"), re.M))
    if bad := set(settings) - known:
        raise ValueError(f"not in settings.ini: {', '.join(sorted(bad))}. It has: {', '.join(sorted(known))}")
    return {"RECOMP_" + k.upper(): str(v) for k, v in settings.items()}


def parse_inputs(text, hz=30):
    """'30 lup+a, 4 b, 60' -> [(30, 'lup+a'), (4, 'b'), (60, '')]. '1.5s lup': seconds, at `hz` ticks each."""
    out = []
    for part in text.split(","):
        n, _, held = part.strip().partition(" ")
        if re.fullmatch(r"\d*\.?\d+s", n):
            n = str(round(float(n[:-1]) * hz))
        if not n.isdigit() or not int(n):
            raise ValueError(f"'{part.strip()}': want '<ticks> <buttons>', like '30 lup+a' or '60', or seconds: '1.5s lup'")
        out.append((int(n), check_held(held)))
    if sum(n for n, _ in out) > MAX_TICKS:
        raise ValueError(f"over {MAX_TICKS} ticks at once")
    return out


def check_held(held):
    held = held.replace(" ", "")
    names = {**DIGITAL, **ANALOG, **STICK}
    if bad := [h for h in held.split("+") if h and h not in names]:
        raise ValueError(f"no button {bad[0]!r}; there are {', '.join(names)}")
    return held


class Session:
    def __init__(self, name, level=None, skip_intro=True, seed=1, settings=None, pictures=True, show=False, speed=0, wav=False, build=BUILD):
        """level=None stays at boot, for the title and its menus."""
        if level is not None and level not in LEVELS:
            raise ValueError(f"no level {level!r}; there are {', '.join(LEVELS)}")
        exe = ROOT / build / "bin" / ("otogi.exe" if WINDOWS else "otogi")
        if build == BUILD and os.environ.get("OTOGI_EXE"):
            exe = Path(os.environ["OTOGI_EXE"])
        if not exe.exists():
            raise ValueError(f"{exe} is not built: zig build -p {build}")
        self.how = dict(name=name, level=level, skip_intro=skip_intro, seed=seed, settings=settings or {}, pictures=pictures, show=show, speed=speed, wav=wav, build=build)
        self.steps = []  # (ticks, held), ("write", at, kind, value), ("key", name, down), ("click", what)
        # or ("place" | "enemy" | "freeze" | "look", ...)
        self.g = Game(name, exe=exe, show=show, pictures=pictures, wav=wav, timeout=60, env=settings_env(settings or {}))
        try:
            if level:
                enter_level(self.g, level, seed)
                if skip_intro:
                    take_control(self.g)
            else:
                self.g.seed(seed)
            self.g.speed(speed)
        except BaseException:
            self.close()
            raise
        self.start_tick = self.g.ticks

    def close(self):
        self.g.proc.kill()
        self.g.close()

    def _played(self, t0, held):
        n = self.g.ticks - t0
        if n and self.steps and isinstance(self.steps[-1][0], int) and self.steps[-1][1] == held:
            self.steps[-1] = (self.steps[-1][0] + n, held)
        elif n:
            self.steps.append((n, held))

    def step(self, ticks, held=""):
        t0 = self.g.ticks
        self.g.step(ticks, held)
        self._played(t0, held)

    def run_until(self, condition, ticks, held=""):
        """How many ticks it took, or None if it did not happen."""
        when, t0 = parse_condition(condition), self.g.ticks
        while not when(self):
            if self.g.ticks - t0 >= ticks:
                return None
            self.step(1, held)
        return self.g.ticks - t0

    def pictures(self, path, ticks=1, held="", per_tick=1, every=1, cols=6, shrink=3, label=True):
        if not self.how["pictures"]:
            raise ValueError("this session draws nothing: start with pictures=True")
        t0 = self.g.ticks
        shots = self.g.record(ticks, held, per_tick, every)
        self._played(t0, held)
        return strip(shots, path, cols, shrink, label)

    def clip(self, path, inputs, per_tick=1):
        """Play `inputs` (as parse_inputs gives them) into an MP4 at the game's speed, no sound. per_tick=2 shows our
        blended pictures too. -> (the video, a sheet of 8 stills taken from it)"""
        if not self.how["pictures"]:
            raise ValueError("this session draws nothing: start with pictures=True")
        if not (ffmpeg := shutil.which("ffmpeg")):
            raise ValueError("ffmpeg is not on PATH: use screenshot or record")
        seconds = sum(n for n, _ in inputs) / self.g.hz
        if not 0.5 <= seconds <= CLIP_SECONDS:
            raise ValueError(f"that is {seconds:.1f} s; a clip is 0.5 to {CLIP_SECONDS}")
        path, sheet = Path(path), Path(path).with_suffix(".png")
        rate = int(min(8e6, CLIP_MB * 6e6 / seconds))  # bits a second: three quarters of what fits
        out = None
        try:
            for n, held in inputs:
                while n:
                    some, t0 = min(n, 30), self.g.ticks  # pictures are 1 MB and more each on disk: a second at a time
                    shots = self.g.record(some, held, per_tick)
                    self._played(t0, held)
                    n -= some
                    for f in shots:
                        d = f.read_bytes()
                        if not out:
                            w, h = struct.unpack_from("<ii", d, 18)
                            out = subprocess.Popen([ffmpeg, "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "bgra", "-s", f"{w}x{h}", "-r", str(self.g.hz * per_tick), "-i", "-",
                                                    "-vf", "vflip,crop=trunc(iw/2)*2:trunc(ih/2)*2", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-maxrate", str(rate), "-bufsize", str(rate),
                                                    "-movflags", "+faststart", str(path)], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
                        out.stdin.write(d[54:54 + w * h * 4])
            _, err = out.communicate()
        except OSError:  # ffmpeg ended early
            _, err = out.communicate() if out else (None, b"no pictures")
        finally:
            if out and out.poll() is None:
                out.kill()
        if not out or out.returncode:
            raise ValueError(f"ffmpeg: {err.decode(errors='replace')[-500:]}")
        subprocess.run([ffmpeg, "-y", "-loglevel", "error", "-i", str(path), "-vf", f"fps={8 / seconds},scale=480:-2,tile=4x2", "-frames:v", "1", str(sheet)],
                       check=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
        return path, sheet

    def write(self, at, kind, value):
        check_range(at, kind, 1)
        value = float(value) if kind == "f32" else int(value)
        self.g.write(at, struct.pack("<" + KINDS[kind], value))
        self.steps.append(("write", at, kind, value))

    def key(self, name, down=None):
        """A key of the keyboard: pressed and let go, or only one of these."""
        if name not in menus.KEYS:
            raise ValueError(f"no key {name!r}; there are {', '.join(menus.KEYS)}")
        for d in (True, False) if down is None else (down,):
            self.g.key(menus.KEYS[name], d)
        self.steps.append(("key", name, down))

    def click(self, what):
        menus.click(self.g, what)
        self.steps.append(("click", what))

    def place(self, x, y, z, yaw=None):
        world.place(self.g, x, y, z, yaw, ticks=0)
        self.steps.append(("place", x, y, z, yaw))

    def enemy(self, slot, at=None, hp=None, behaviour=None, hold=None):
        """Change what is given of enemy `slot`. hold: True keeps it standing there, False lets it go."""
        if hold is False:
            world.release(self.g, slot)
        if at is not None:
            world.move(self.g, slot, *at)
        if hp is not None:
            world.hurt(self.g, slot, hp)
        if behaviour is not None:
            world.behave(self.g, slot, behaviour)
        if hold:
            world.hold(self.g, slot)
        self.steps.append(("enemy", slot, at, hp, behaviour, hold))

    def freeze(self, on):
        world.still(self.g, on)
        self.steps.append(("freeze", on))

    def look(self, target, yaw, pitch=0.0, away=0):
        world.around(self.g, target, yaw, pitch, away)
        self.steps.append(("look", target, yaw, pitch, away))

    def read(self, at, kind="u32", count=1):
        check_range(at, kind, count)
        return struct.unpack(f"<{count}{KINDS[kind]}", self.g.read(at, count * struct.calcsize(KINDS[kind])))

    def state(self):
        """What the game is at. hash: of all the game's variables; two runs with the same
        steps have the same one at the same tick."""
        g, s = self.g, self.g.state()
        pages = g.pages()
        some = struct.pack("<%dQ" % sum(n // 4096 for _, n in STATE), *(pages[k] for at, n in STATE for k in range(at // 4096, (at + n) // 4096)))
        screen, item, question = menus.where(g)
        return s | dict(screen=screen, item=item, question=question, scene=in_scene(g), position=[round(v, 1) for v in position(g)], action=g.u32(ACTION), hash=f"{zlib.crc32(some):08x}")

    def play(self, steps):
        for s in steps:
            self.step(*s) if isinstance(s[0], int) else getattr(self, s[0])(*s[1:])

    def replayed(self, to_tick):
        """A new session, played as this one was up to `to_tick`: before any write there."""
        if not self.start_tick <= to_tick <= self.g.ticks:
            raise ValueError(f"this session has ticks {self.start_tick} to {self.g.ticks}")
        self.close()
        new, at = Session(**self.how), self.start_tick
        for s in self.steps:
            if at >= to_tick:
                break
            if isinstance(s[0], int):
                new.step(min(s[0], to_tick - at), s[1])
                at += s[0]
            else:
                new.play([s])
        return new


def check_range(at, kind, count):
    if kind not in KINDS:
        raise ValueError(f"kind is one of {', '.join(KINDS)}")
    if not 0 <= at <= RAM - count * struct.calcsize(KINDS[kind]) or not 1 <= count <= 1024:
        raise ValueError("outside the game's 64 MB, or not 1 to 1024 values")


def parse_condition(text):
    """'hp < 500', 'action == 8', 'level == Red Sea', 'x > -70000', 'u32:0x1D80EC == 1'
    -> a test of a Session. Names: tick, live, scene, level, screen, item, question (menus.py), hp, hp_max, action, x, y, z,
    enemies (how many live), enemy3.hp (or another field of world.Enemy; not true of one that is not there)."""
    m = re.fullmatch(r"\s*([\w:.]+)\s*(==|!=|<=|>=|<|>)\s*(.+?)\s*", text)
    if not m:
        raise ValueError(f"{text!r}: want '<what> <op> <value>', like 'hp < 500'")
    what, op, want = m.groups()
    if ":" in what:
        kind, at = what.split(":")
        at = int(at, 0)
        check_range(at, kind, 1)
        get = lambda s: s.read(at, kind)[0]
    elif foe := re.fullmatch(r"enemy(\d+)\.(\w+)", what):
        slot, field = int(foe[1]), foe[2]
        if field not in world.Enemy._fields:
            raise ValueError(f"an enemy has {', '.join(world.Enemy._fields)}")
        get = lambda s: next((getattr(e, field) for e in world.enemies(s.g) if e.slot == slot), float("nan"))
    elif what == "enemies":
        get = lambda s: len(world.enemies(s.g))
    elif what in ("x", "y", "z"):
        get = lambda s: position(s.g)["xyz".index(what)]
    elif what in ("screen", "item", "question"):
        get = lambda s: str(dict(zip(("screen", "item", "question"), menus.where(s.g)))[what])
    elif what == "action":
        get = lambda s: s.g.u32(ACTION)
    elif what == "scene":
        get = lambda s: in_scene(s.g)
    elif what in ("tick", "live", "level", "hp", "hp_max"):
        get = lambda s: s.g.state()[what]
    else:
        raise ValueError(f"nothing called {what!r}: tick, live, scene, level, screen, item, question, hp, hp_max, action, x, y, z, enemies, enemy3.hp, or u32:0x1D80EC")
    if what == "level":
        if want not in LEVELS or op not in ("==", "!="):
            raise ValueError(f"no level {want!r}; there are {', '.join(LEVELS)}")
    elif what in ("screen", "item", "question"):
        pass  # the words, as shown; None for nothing
    elif want.lower() in ("true", "false"):
        want = want.lower() == "true"
    else:
        want = int(want, 0) if re.fullmatch(r"-?(0x[\da-fA-F]+|\d+)", want) else float(want)
    return lambda s: OPS[op](get(s), want)


def failed(session, checks):
    return [c for c in checks if not parse_condition(c)(session)]


def scenario(name, start, steps, checks):
    """What a saved test runs: play the steps with nothing drawn, then every check must hold."""
    s = Session(name, pictures=any(x[0] in ("key", "click") for x in steps), **start)
    try:
        s.play(steps)
        assert not (bad := failed(s, checks)), f"not so: {bad}; {s.state()}"
    finally:
        s.close()


def save(session, name, description, checks, folder=ROOT / "tests" / "e2e"):
    """-> (the test's file, the checks that do not hold right now)"""
    if not re.fullmatch(r"[a-z][a-z0-9_]{2,60}", name):
        raise ValueError("name: small letters, digits and _, like falls_through_bridge")
    if not checks:
        raise ValueError("give at least one check: a scenario without one always passes")
    bad = failed(session, checks)
    start = {k: session.how[k] for k in ("level", "skip_intro", "seed", "settings")}
    text = f'''{description.strip()!r}
from session import scenario


def test_{name}():
    scenario(
        {name!r},
        start={start!r},
        steps=[
{"".join(f"            {s!r},{chr(10)}" for s in session.steps)}        ],
        checks={checks!r},
    )
'''
    path = Path(folder) / f"test_{name}.py"
    with open(path, "x", encoding="utf-8", newline="\n") as f:  # never over another
        f.write(text)
    return path, bad
