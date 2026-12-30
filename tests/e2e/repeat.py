"""Do two runs match? Plays the same inputs in a level several times and compares the
player and the camera after every tick, and all the game's variables every 60 or so.

    python tests/e2e/repeat.py [--runs 10] [--ticks 1800] [--level "Forbidden Mansion"] [--jobs 4]
"""
import argparse, random, sys, time
from concurrent.futures import ThreadPoolExecutor
from otogi import EYE, HP, LEVELS, PLAYER, STATE, Game, GameDied, enter_level


def inputs(ticks, seed=7):
    """A fixed, busy player: (held, ticks) runs, camera, jumps and attacks included."""
    r, left = random.Random(seed), ticks
    while left > 0:
        n = min(left, r.randint(3, 25))
        move = r.choice(["", "lup", "lup", "lup", "lleft", "lright", "ldown"])
        act = r.choice(["", "", "a", "b", "y", "x", "rt", "lt", "rleft", "rright"])
        yield "+".join(filter(None, (move, act))), n
        left -= n


def play(i, a):
    with Game(f"repeat{i}") as g:
        enter_level(g, a.level)
        g.hash(PLAYER, EYE)
        out, pages = [], []  # pages: (tick, a hash of each 4 KB page of STATE)
        for held, n in inputs(a.ticks):
            out += g.step(n, held)
            if len(out) == a.ticks or len(out) >= 60 * (len(pages) + 1):
                p = g.pages()
                pages.append((len(out), {k * 4096: p[k] for at, size in STATE for k in range(at // 4096, (at + size) // 4096)}))
        eye = [round(g.f32(EYE[0] + 4 * k), 3) for k in range(3)]
        return out, pages, g.f32(HP), eye


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--runs", type=int, default=10)
    p.add_argument("--ticks", type=int, default=1800)
    p.add_argument("--level", choices=LEVELS, default="Forbidden Mansion", metavar="NAME")
    p.add_argument("--jobs", type=int, default=4)
    a = p.parse_args()
    t0, bad, first = time.monotonic(), 0, None
    with ThreadPoolExecutor(a.jobs) as ex:
        for i, f in enumerate([ex.submit(play, i, a) for i in range(a.runs)]):
            try:
                hashes, pages, hp, eye = f.result()
            except GameDied as e:
                print(f"run {i}: DIED: {e}")
                bad += 1
                continue
            first = first or (hashes, pages)
            diff = next((f"DIFFERS from tick {t}" for t, (x, y) in enumerate(zip(first[0], hashes)) if x != y), None)
            diff = diff or next((f"DIFFERS by tick {t} at {', '.join(f'{k:X}' for k in y if x[k] != y[k])[:80]}"
                                 for (t, x), (_, y) in zip(first[1], pages) if x != y), None)
            bad += diff is not None
            print(f"run {i}: {diff or 'same'}  last {hashes[-1]:016x}  hp {hp:.0f}  eye {eye}", flush=True)
    print(f"{a.level}: {a.runs - bad} of {a.runs} match over {a.ticks} ticks, {time.monotonic() - t0:.0f} s")
    return bad != 0


if __name__ == "__main__":
    sys.exit(main())
