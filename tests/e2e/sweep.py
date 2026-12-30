"""Is anything in view left out of the picture? Turns a camera around in each level, the world standing still.

    python tests/e2e/sweep.py [--level "Red Sea" ...] [--jobs 6] [--turns 24] [--set widescreen=0]

From where the player starts and from above every enemy. Needs OTOGI_EXE, as levels.py. Pictures of what it
finds, drawn as always and with nothing left out, go to logs/e2e/sweep/<level>.png. See world.left_out.
"""
import argparse, math, sys
from concurrent.futures import ThreadPoolExecutor
from otogi import LEVELS, ROOT, Game, GameDied, enter_level, strip, take_control
import world

OUT = ROOT / "logs" / "e2e" / "sweep"
ABOVE = 3000  # over an enemy: from inside one, the game itself leaves out arms and tails of its neighbours


def level(name, turns, env, tag=""):
    with Game(f"sweep-{name.replace(chr(39), '')}{tag}", timeout=60, env=env) as g:
        enter_level(g, name)
        take_control(g)
        spots = [("start", world.camera(g)[0])] + [(f"enemy {e.slot}", (e.x, e.y + ABOVE, e.z)) for e in world.enemies(g)]
        found, keep, looked = [], [], 0
        with world.frozen(g):
            for spot, eye in spots:
                looked += turns
                for yaw, points in world.sweep(g, eye, turns):
                    xs = [x for x, _ in points]
                    found.append(f"{spot}, {math.degrees(yaw):.0f} degrees: {len(points)} points, columns {min(xs)}-{max(xs)}")
                    if len(keep) < 12:
                        world.look(g, eye, yaw)
                        for i, fov in enumerate((0, world.WIDE)):
                            g.cull_fov(fov)
                            f, = g.record(1)
                            keep.append(f.replace(g.dir / f"shot_{len(keep) // 2}_{i + 1}of2.bmp"))
                        g.cull_fov()
        OUT.mkdir(parents=True, exist_ok=True)
        if keep:
            strip(keep, OUT / f"{name.replace(chr(39), '')}{tag}.png", cols=2, shrink=2)
        for f in keep:
            f.unlink()
        return looked, found


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--level", nargs="*", default=list(LEVELS), choices=list(LEVELS), metavar="NAME")
    p.add_argument("--jobs", type=int, default=6)
    p.add_argument("--turns", type=int, default=24)
    p.add_argument("--set", nargs="*", default=[], metavar="NAME=VALUE", help="settings, as in settings.ini")
    a = p.parse_args()
    env = {f"RECOMP_{k.upper()}": v for k, v in (s.split("=") for s in a.set)}
    tag = "".join(f"-{s.replace('=', '-')}" for s in a.set)

    def one(name):
        try:
            return level(name, a.turns, env, tag)
        except GameDied as e:
            return 0, [str(e)]

    bad = 0
    with ThreadPoolExecutor(a.jobs) as ex:
        for name, (looked, found) in zip(a.level, ex.map(one, a.level)):
            bad += bool(found)
            print(f"{name:18} {looked:4} views  {'ok' if not found else f'{len(found)} leave something out'}", flush=True)
            for f in found[:4]:
                print(f"{'':20}{f}")
    print(f"{len(a.level) - bad} of {len(a.level)} levels ok")
    return bad


if __name__ == "__main__":
    sys.exit(bool(main()))
