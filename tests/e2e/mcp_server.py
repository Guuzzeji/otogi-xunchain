"""MCP server: an agent plays the game through these tools, one game at a time, hidden and
silent. .mcp.json starts it. Needs `mcp` in .venv and a build in logs/e2e/build.
"""
import functools, math, os, re, threading
from typing import Annotated, Literal

from mcp.server.mcpserver import Image, MCPServer
from mcp.server.mcpserver.exceptions import ToolError
from pydantic import Field

from menus import KEYS, ours
from otogi import LEVELS, ROOT, GameDied, strip
import sound, world
from session import BUILD, MAX_TICKS, Session, check_held, parse_inputs, save

NAME = f"mcp-{os.getpid()}"  # its folder in logs/e2e: agents at the same time do not meet
OUT = ROOT / "logs" / "e2e" / NAME

server = MCPServer("otogi", instructions="""Plays Otogi: Myth of Demons, one tick at a time (1/30 s; with the setting logic_fps 60 or 72, 1/60 or 1/72 s). Call start first; the game stands still between calls. \
The same start and the same steps always give the same game, so any moment can be replayed. \
Buttons: a jumps, b light attack, y great attack, rt dashes, start pauses; sticks lup ldown lleft lright (move), rup rdown rleft rright (camera). Join with +.""")
lock = threading.RLock()  # key and click call own_menus
session: Session | None = None
pictures_taken = 0
Ticks = Annotated[int, Field(ge=1, le=MAX_TICKS)]


def tool(f):
    """A tool that has the game to itself, and tells the agent what went wrong."""
    @functools.wraps(f)
    def call(*args, **kw):
        global session
        with lock:
            try:
                return f(*args, **kw)
            except (ValueError, FileExistsError) as e:
                raise ToolError(str(e))
            except GameDied as e:
                stuck = re.findall(r"\[HARNESS\].*stuck.*", (OUT / "otogi.log").read_text(errors="replace")) if (OUT / "otogi.log").exists() else []
                played = f" Played from tick {session.start_tick}: {session.steps}." if session else ""
                if session:
                    session.close()
                    session = None
                raise ToolError(f"The game is gone: {e}. {' '.join(stuck[-2:])}{played} Call start again.")
    return server.tool()(call)


def picture(kind):
    """A new file each time: a report may point at an earlier one."""
    global pictures_taken
    pictures_taken += 1
    return OUT / f"{pictures_taken:03}-{kind}-{game().g.ticks + 1}.png"


def game():
    if not session:
        raise ToolError("No game is running: call start")
    return session


@tool
def start(level: Annotated[str | None, Field(description=f"One of: {', '.join(LEVELS)}. None stays at boot, for the title and menus")] = None,
          skip_intro: Annotated[bool, Field(description="In a level: skip the opening shots and return once the player obeys the stick")] = True,
          pictures: Annotated[bool, Field(description="False draws nothing: fastest, but no screenshot, record or metrics")] = True,
          settings: Annotated[dict[str, str | int | float] | None, Field(description="Player settings as in settings.ini, e.g. {'widescreen': 0}")] = None,
          seed: int = 1,
          show: Annotated[bool, Field(description="Show the window, for the user to watch; then give speed 1 too")] = False,
          speed: Annotated[float, Field(ge=0, le=8, description="See the speed tool")] = 0,
          wav: Annotated[bool, Field(description="Record the sound to audio.wav, still silent")] = False,
          build: Annotated[str, Field(description="Folder of another build in the repo, e.g. one without a fix")] = BUILD) -> dict:
    """Start the game (ending the one that runs), from fresh saves of its own. About 10 s."""
    global session
    if session:
        session.close()
        session = None
    session = Session(NAME, level, skip_intro, seed, settings, pictures, show, speed, wav, build)
    return session.state()


@tool
def stop() -> str:
    """End the game."""
    global session
    game().close()
    session = None
    return f"Ended. Its log, pictures and sound are in {OUT}"


@tool
def step(inputs: Annotated[str, Field(description="'<ticks> <buttons held>' in order, e.g. '30 lup+a, 4 b, 60'. 30 ticks are a second (or as many as logic_fps says); '1.5s lup' is in seconds at any rate; hold a button at least 2")]) -> dict:
    """Play. Returns the state after it."""
    for n, held in parse_inputs(inputs, game().g.hz):
        game().step(n, held)
    return game().state()


@tool
def run_until(condition: Annotated[str, Field(description="'hp < 500', 'action == 0', 'level == Red Sea', 'x > -70000', 'live == true', 'enemies == 0', 'enemy3.hp < 500', 'u32:0x1D80EC == 1'. Names: tick live scene level screen item question hp hp_max action x y z enemies enemy<slot>.<field>, or kind:address")],
              ticks: Ticks = 600, held: str = "") -> dict:
    """Play, `held` down, until the condition is true, `ticks` at most."""
    n = game().run_until(condition, ticks, check_held(held))
    return {"happened": n is not None, "took": n} | game().state()


@tool
def state() -> dict:
    """Tick, level, the menu on screen, the item its cursor is on and what it asks, health, player position (x, y up, z), action (0 stands, 8 light attack), camera, whether a scene plays, and a hash of
    all the game's variables: equal hashes at equal ticks mean two runs are the same."""
    return game().state()


@tool
def screenshot() -> list:
    """The screen, full size. Runs one tick with nothing held."""
    path = game().pictures(picture("tick"), cols=1, shrink=1, label=False)
    return [str(path), Image(path)]


@tool
def record(ticks: Ticks, held: str = "",
           per_tick: Annotated[int, Field(ge=1, le=8, description="Over 1 adds pictures in between, blended as at a high frame rate")] = 1,
           every: Annotated[int, Field(ge=1, description="A picture only every so many ticks, for longer spans")] = 1,
           shrink: Annotated[int, Field(ge=1, le=6, description="1 is full size")] = 3,
           cols: Annotated[int, Field(ge=1, le=12)] = 6) -> list:
    """Play while taking pictures; returns them on one sheet, at most 64. Green 812: tick 812 as the game drew it.
    Red 812.3: blended by our renderer, so a fault only in red ones is in its interpolation."""
    count = ticks // every * per_tick
    if not 1 <= count <= 64:
        raise ToolError(f"that is {count} pictures; between 1 and 64 fit")
    path = game().pictures(picture("strip"), ticks, check_held(held), per_tick, every, cols, shrink)
    return [str(path), Image(path)]


@tool
def clip(inputs: Annotated[str, Field(description="As for step, e.g. '30 lup, 4 b, 60'; 0.5 to 30 s in all")],
         per_tick: Annotated[int, Field(ge=1, le=2, description="2 shows the pictures our renderer blends in between too: for changes to interpolation")] = 1) -> list:
    """Play into an MP4 at the game's speed, no sound, under 10 MB: a demo for a pull request. Returns the video's path and
    stills from it, to check that it shows what it should. Needs ffmpeg. start with settings={'scale': 2} for a sharper one."""
    video, sheet = game().clip(picture("clip").with_suffix(".mp4"), parse_inputs(inputs, game().g.hz), per_tick)
    return [str(video), Image(sheet)]


@tool
def metrics() -> dict:
    """What the last frame cost on this PC: game and render milliseconds, draws, texture uploads."""
    if not game().how["pictures"]:
        raise ToolError("this session draws nothing: start with pictures=True")
    return game().g.metrics()


@tool
def heard(seconds: Annotated[int, Field(ge=1, le=60)] = 10) -> dict:
    """The last seconds of sound, judged: loudness of each (0 to 32767), roughness (music and voices under 0.2, noise
    about 0.5) and faults: silence of 3 s and more, noise. Needs start(wav=True). Loading screens are silent."""
    g = game()
    if not g.how["wav"]:
        raise ToolError("nothing is recorded: start with wav=True")
    each = sound.heard(OUT / "audio.wav", max(0, sound.recorded(g.g) - seconds - 1))
    return dict(loudness=[round(l) for l, _ in each], roughness=[round(r, 3) for _, r in each], faults=sound.faults(each))


@tool
def speed(times: Annotated[float, Field(ge=0, le=8)]) -> str:
    """For a watching user: 1 is the game's speed, 0.25 slow motion, 0 (the start) as fast as it runs. Only the
    wait between ticks changes, never what happens; pictures need no slow motion."""
    game().g.speed(times)
    game().how["speed"] = times
    return f"speed {times:g}"


@tool
def key(name: Annotated[str, Field(description=f"One of: {', '.join(KEYS)}")]) -> list[dict]:
    """Press and let go a key, for our own menus: f10 opens pause and settings (arrows, enter, esc, q and e for
    tabs; the game stands still, so close it before the next step), f1 the debug menu. Returns what they show."""
    game().key(name)
    return own_menus()


@tool
def click(what: Annotated[str, Field(description="An element's id or its text, from own_menus")]) -> list[dict]:
    """Click in our own menus (F1, F10). Returns what they show then."""
    game().click(what)
    return own_menus()


@tool
def own_menus() -> list[dict]:
    """What our own menus (F10, F1) show: each control and text with its box (x y w h, pixels), how much of it can be
    seen (1 all), and focus (2: with its ring drawn)."""
    return [dict(id=e.id, text=e.text, box=e.box, shown=round(e.shown, 2), focus=e.focus, control=e.stop, classes=e.classes)
            for e in ours(game().g) if e.text or e.stop]


@tool
def own_menus_picture() -> list:
    """Our own menus as drawn, also while F10 holds the game (screenshot needs the game to run on)."""
    ours(game().g, picture=True)
    path = strip([OUT / "logs" / "menu.bmp"], picture("menu"), cols=1, shrink=1, label=False)
    return [str(path), Image(path)]


Degrees = Annotated[float, Field(ge=-360, le=360)]


@tool
def place(x: float, y: float, z: float, facing: Annotated[Degrees | None, Field(description="0 is +z, 90 is +x")] = None) -> str:
    """Put the player somewhere, from the next step; they fall to the ground from there, or out of the level where there
    is none. y is up; the player is some 1,300 tall."""
    game().place(x, y, z, None if facing is None else math.radians(facing))
    return "placed: step some 60 ticks for them to land"


@tool
def enemies() -> list[dict]:
    """The living enemies that are in the level now (more come as the player gets near): slot, hp, place, facing in
    degrees, how far away, behaviour (17 comes for the player, 18 closes in, 13 stands; differs by kind), action."""
    return [e._asdict() | dict(x=round(e.x), y=round(e.y), z=round(e.z), yaw=round(math.degrees(e.yaw)), away=round(e.away))
            for e in world.enemies(game().g)]


@tool
def set_enemy(slot: Annotated[int, Field(ge=0, lt=world.FOE_MAX)], at: Annotated[list[float] | None, Field(min_length=3, max_length=3, description="x, y, z")] = None,
              hp: Annotated[int | None, Field(ge=0)] = None, behaviour: Annotated[int | None, Field(ge=0, le=255)] = None,
              hold: Annotated[bool | None, Field(description="True keeps it standing where it is, false lets it go")] = None) -> list[dict]:
    """Move an enemy, set its health, switch its behaviour, or hold it. Returns the enemies."""
    if slot not in [e.slot for e in world.enemies(game().g)]:
        raise ToolError(f"no living enemy {slot} here now: see enemies")
    game().enemy(slot, at, hp, behaviour, hold)
    return enemies()


@tool
def freeze(on: bool) -> str:
    """Hold the world still, without the pause menu or the on-screen display, to look around with camera. The game
    goes on, with its own camera, when off."""
    game().freeze(on)
    return "frozen: use camera, then screenshot" if on else "goes on"


@tool
def camera(at: Annotated[list[float], Field(min_length=3, max_length=3, description="x, y, z")], yaw: Degrees, pitch: Annotated[float, Field(ge=-89, le=89, description="Down is positive")] = 0,
           away: Annotated[float, Field(ge=0, description="0: the camera is at `at`. Else it looks at that point from so far: 4000 for the player")] = 0) -> str:
    """Put the camera anywhere while frozen; screenshot then shows it. yaw 0 looks along +z, 90 along +x."""
    game().look(tuple(at), math.radians(yaw), math.radians(pitch), away)
    return "set"


@tool
def left_out() -> dict:
    """While frozen: is something in view here and yet not drawn, as things at the edges once were in widescreen? Counts
    the picture's points (every 3rd pixel) that change once the game may leave nothing out. A few are noise."""
    g = game()
    if not g.how["pictures"]:
        raise ToolError("this session draws nothing: start with pictures=True")
    t0 = g.g.ticks
    points = world.left_out(g.g)
    g._played(t0, "")
    return dict(points=len(points), columns=[min(x for x, _ in points), max(x for x, _ in points)] if points else None)


Kind = Literal["u8", "u16", "u32", "i32", "f32"]


@tool
def read_memory(address: Annotated[str, Field(description="Guest address, e.g. '0x13C9210'")], kind: Kind = "u32",
                count: Annotated[int, Field(ge=1, le=1024)] = 1) -> list[float]:
    """Read the game's variables. docs/notes/ui/cheats-and-addresses.md lists known ones."""
    return list(game().read(int(address, 0), kind, count))


@tool
def write_memory(address: str, value: float, kind: Kind = "u32") -> str:
    """Set one of the game's variables, e.g. 0 as f32 at 0x13D8BA8 kills the player. Kept as a step of the session."""
    game().write(int(address, 0), kind, value)
    return "written"


@tool
def replay(to_tick: int) -> dict:
    """Start over and play the same steps up to `to_tick`: go back to just before something, then look closer or do
    something else. Later steps are forgotten."""
    global session
    session = game().replayed(to_tick)
    return session.state()


@tool
def save_scenario(name: Annotated[str, Field(description="Like falls_through_bridge")],
                  description: Annotated[str, Field(description="What goes wrong or must keep working, for a person")],
                  checks: Annotated[list[str], Field(description="Conditions, as for run_until, that must hold after the last step")]) -> str:
    """Save this session's steps as the test tests/e2e/test_<name>.py. For a bug, write the checks for how it
    should be: the test then fails until it is fixed."""
    path, bad = save(game(), name, description, checks)
    return f"{path}. Now: " + (f"fails, not so: {bad}" if bad else "every check holds")


if __name__ == "__main__":
    server.run()
