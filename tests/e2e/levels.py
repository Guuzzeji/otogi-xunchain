"""Does every level load, play and repeat? Plays each twice with the same inputs and
compares the player and camera after every tick and all the game's variables as it goes.

    python tests/e2e/levels.py [--level "Red Sea" "Sea of Fire" ...] [--ticks 600] [--jobs 4] [--inputs 7]

Pictures of each level's first run: logs/e2e/<level> 1/logs/frame_N.bmp.
"""
import argparse, re, sys, time
from concurrent.futures import ThreadPoolExecutor
from otogi import HP, LEVELS, Game, GameDied, enter_level
from repeat import difference, play

SHOTS = (210, 330, 450, 590)  # ticks after the level goes live; it fades in from black until about 200


def opened(g):
    """The map whose files the game read last, by its log: 'm004'."""
    log = (g.dir / "otogi.log").read_text(errors="replace")
    return re.findall(r"\\map\\(m\d+)\\map\.dat", log, re.I)[-1].lower()


def run(level, i, ticks, inputs=7):
    """-> (result, detail, what play() gave)"""
    want = f"m{LEVELS[level]:03}"
    shots = list(SHOTS) if i == 1 else []
    down = []  # ticks at which the player had no HP
    with Game(f"{level} {i}") as g:
        for old in (g.dir / "logs").glob("frame_*.bmp"):
            old.unlink()

        def look(t):
            if g.f32(HP) <= 0:
                down.append(t)
            if shots and t >= shots[0]:
                shots.pop(0)
                (g.dir / "logs" / "drawlog").touch()  # the next frame goes to logs/frame_N.bmp

        try:
            enter_level(g, level)
            live, got, t0 = g.ticks, ([], []), time.monotonic()
            if opened(g) == want:
                got = play(g, ticks, look, inputs)
            ms = (time.monotonic() - t0) * 1000 / ticks
            detail = f"live {live}  hp {g.f32(HP):.0f}  {ms:.1f} ms a tick" + (f"  died by tick {down[0]}" if down else "")
        except GameDied as e:
            if "did not start" not in str(e):
                return "hung" if "hung" in str(e) else "died", str(e), None
            detail = str(e)
        if opened(g) != want:  # sent to another level, or left in or back to the hub
            return "wrong level", f"{opened(g)}, not {want}: {detail}", None
        return "ok", detail, (*got, live)


def level_line(level, a, ex):
    one, two = [f.result() for f in [ex.submit(run, level, i, a.ticks, a.inputs) for i in (1, 2)]]
    result, detail, _ = next((r for r in (one, two) if r[0] != "ok"), two)
    if result == "ok":
        diff = difference(one[2], two[2]) or (one[2][2] != two[2][2] and f"live {one[2][2]} and")
        if diff:
            result, detail = "differs", f"{diff}  {detail}"
    print(f"{level:18} {result:12} {detail}", flush=True)
    return result == "ok"


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--level", choices=LEVELS, nargs="+", default=list(LEVELS), metavar="NAME")
    p.add_argument("--ticks", type=int, default=600)
    p.add_argument("--jobs", type=int, default=4)
    p.add_argument("--inputs", type=int, default=7, help="another number plays other inputs")
    a = p.parse_args()
    with ThreadPoolExecutor(a.jobs) as games, ThreadPoolExecutor(max(1, a.jobs // 2)) as pairs:
        good = sum(pairs.map(lambda l: level_line(l, a, games), a.level))
    print(f"{good} of {len(a.level)} levels ok")
    return good != len(a.level)


if __name__ == "__main__":
    sys.exit(main())
