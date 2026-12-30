"""Does the game play the same at 60 and 72 steps a second (settings.ini logic_fps) as at its own 30?
Plays the same scenario, timed in seconds, at each rate and compares what came of it.

    python tests/e2e/rates.py [--level "Forbidden Mansion" ...] [--rates 30 60 72 60raw] [--seeds 1 2] [--seconds 15]

60raw: nothing corrected, only the step halved (the xemu 60 fps patch): shows what a fix is worth.
--moves and --attack are runs at that rate from the start. --level is the same moment of a run at 30, switched there,
while the player stands; the player's own speeds stay those of 30 then, so being knocked back or falling is not to be
compared. Averages over --seeds, each a later moment, as fights differ (+- is how much, at 30). "1st s" is the best
measure of speed: nothing had time to go another way.
Rows further than --within from 30, and than that spread, are marked and make it fail.
"""
import argparse, math, os, statistics, struct, sys, time
from concurrent.futures import ThreadPoolExecutor
from otogi import ACTION, EYE, HP, HP_MAX, LEVELS, ROOT, WINDOWS, Game, GameDied, enemies, enter_level, position, take_control
from session import BUILD

MP = 0x13D8BB4  # f32
SAMPLES = 6  # a second: a whole number of ticks at 30, 60 and 72


def moves(g):
    """The player alone: how far, how high, how long."""
    out, sec = {}, lambda s: round(s * g.hz)

    def timed(held, done, limit=6):
        g.step(sec(2 / 15), held)
        n = g.run_until(done, sec(limit))
        return (n + sec(2 / 15)) / g.hz

    g.step(sec(0.5), "lup")  # up to speed
    a = position(g)
    g.step(sec(1), "lup")
    b = position(g)
    out["walk 1 s"] = math.dist((a[0], a[2]), (b[0], b[2]))
    g.step(sec(1.5))
    out["light attack s"] = timed("b", lambda g: g.u32(ACTION) == 0)
    g.step(sec(1))
    out["great attack s"] = timed("y", lambda g: g.u32(ACTION) == 0)
    g.step(sec(1))
    floor, top, t0 = position(g)[1], 0, g.ticks
    g.step(sec(2 / 15), "a")
    for _ in range(sec(5)):
        g.step()
        top = max(top, position(g)[1] - floor)
        if g.u32(ACTION) == 0:
            break
    out["jump height"], out["jump s"] = top, (g.ticks - t0) / g.hz
    g.step(sec(1))
    a = position(g)
    g.step(sec(2 / 15), "rt+lup")
    g.step(sec(1))
    out["dash"] = math.dist(a, position(g))
    g.step(sec(1))
    c = bearing(g)
    g.step(sec(1), "rright")
    out["camera turn 1 s"] = turn(c, bearing(g))
    g.step(sec(1))
    out["camera after 1 s more"] = turn(c, bearing(g))
    for held in ("b", "", "b", "", "b", "", "b", ""):
        g.step(sec(1 / 6), held)
    out["four light attacks s"] = (g.run_until(lambda g: g.u32(ACTION) == 0, sec(6)) + sec(4 / 3)) / g.hz
    g.step(sec(1))
    m = g.f32(MP)
    g.step(sec(3))
    out["magic drained in 3 s"] = m - g.f32(MP)
    g.step(sec(2 / 15), "x")
    g.step(sec(3))
    out["magic after a spell"] = m - g.f32(MP)
    return out


def bearing(g):
    eye, at = struct.unpack("<3f", g.read(*EYE)), position(g)
    return math.atan2(eye[0] - at[0], eye[2] - at[2])


def turn(a, b):
    return abs((b - a + math.pi) % (2 * math.pi) - math.pi)


def fight(g, seconds, held=("",)):
    """What the enemies do to a player who only stands there, or presses `held` in turn, a sixth of a second each."""
    n, hits, lost, hp = seconds * SAMPLES, 0, 0, g.f32(HP)
    path = turned = fell = alive = dealt = 0.0
    changes, was = 0, {e["id"]: e for e in enemies(g)}
    first = {}
    for k in range(n):
        if k == SAMPLES:
            first = {"1st s: path": path, "1st s: turn": turned, "1st s: fall": fell}
        g.step(g.hz // SAMPLES, held[k % len(held)])
        now = {e["id"]: e for e in enemies(g)}
        for i, e in now.items():
            if i in was and was[i]["type"] == e["type"] and e["age"] > was[i]["age"]:
                o = was[i]
                step = math.dist(o["position"][::2], e["position"][::2])
                if step < 3000:  # further: put there
                    path += step
                turned += turn(o["angle"], e["angle"])
                fell += max(0, o["position"][1] - e["position"][1])
                changes += o["state"] != e["state"]
                alive += 1 / SAMPLES
                dealt += max(0, o["hp"] - e["hp"])
        was = now
        h = g.f32(HP)
        if h < hp - 1:
            hits, lost = hits + 1, lost + hp - h
        g.write(HP, struct.pack("<f", g.u32(HP_MAX)))  # never dies
        hp = g.f32(HP)
    alive = max(alive, 1e-6)
    return first | {"enemies": alive / seconds, "enemy path a s": path / alive, "enemy turn a s": turned / alive, "enemy fall a s": fell / alive,
            "enemy states a s": changes / alive, "hits on the player": hits, "health lost": lost, "damage dealt": dealt}


def run(part, level, rate, seed, seconds):
    hz = int(rate.removesuffix("raw"))
    env = {"RECOMP_LOGIC_RAW": "1"} if rate.endswith("raw") else {}
    try:
        with Game(f"rates {part} {level} {rate} {seed}", pictures=False, env=env | ({"RECOMP_LOGIC_FPS": str(hz)} if part != "fight" else {})) as g:
            enter_level(g, level, seed)
            take_control(g)
            if part == "moves":
                return moves(g)
            g.step(g.at30(40 * seed))
            if part == "fight":  # from the very same moment
                g.rate(hz)
            return fight(g, seconds, ("lup+b", "lup") if part == "attack" else ("",))
    except GameDied as e:
        print(f"{level} {rate} {part} seed {seed}: {e}", flush=True)
        return {}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--level", choices=LEVELS, nargs="*", default=["Sea of Fire", "Eternal Night", "Untamed Winds"], metavar="NAME", help="for the enemies")
    p.add_argument("--attack", choices=LEVELS, nargs="*", default=["Sea of Fire", "Lair of Fire"], metavar="NAME", help="for a player who runs and attacks, entering at the rate")
    p.add_argument("--moves", choices=LEVELS, nargs="*", default=["Forbidden Mansion"], metavar="NAME", help="for the player: somewhere quiet and flat")
    p.add_argument("--rates", nargs="+", default=["30", "60raw", "60", "72"])
    p.add_argument("--seeds", type=int, nargs="+", default=[1, 2, 3, 4, 5])
    p.add_argument("--seconds", type=int, default=10)
    p.add_argument("--within", type=float, default=0.1)
    p.add_argument("--jobs", type=int, default=8)
    a = p.parse_args()
    os.environ.setdefault("OTOGI_EXE", str(ROOT / BUILD / "bin" / ("otogi.exe" if WINDOWS else "otogi")))
    t0, off = time.monotonic(), 0
    parts = [("moves", l, a.seeds[:1]) for l in a.moves] + [("fight", l, a.seeds) for l in a.level] + [("attack", l, a.seeds) for l in a.attack]
    with ThreadPoolExecutor(a.jobs) as ex:
        got = {(p, l, r, s): ex.submit(run, p, l, r, s, a.seconds) for p, l, seeds in parts for r in a.rates for s in seeds}
    for part, l, seeds in parts:
        print(f"\n{l + ', ' + part:30}" + "".join(f"{r:>18}" for r in a.rates))
        res = {r: [x for s in seeds if (x := got[part, l, r, s].result())] for r in a.rates}
        for row in next(iter(res[a.rates[0]]), {}):
            mean = {r: statistics.fmean([x[row] for x in res[r]] or [math.nan]) for r in a.rates}
            one = mean[a.rates[0]]
            first = [x[row] for x in res[a.rates[0]]]
            spread = 2 * statistics.stdev(first) / len(first) ** 0.5 if len(first) > 1 else 0
            line = f"{row:22}{one:17.2f} +-{spread:7.2f}  "
            for r in a.rates[1:]:
                noise = 0 if row.startswith("1st s") else 1.5 * spread
                far = not abs(mean[r] - one) <= max(a.within * abs(one), noise, 1e-6)
                off += far and not r.endswith("raw")
                line += f"{mean[r]:10.2f} {(mean[r] / one - 1) * 100 if one else 0:+5.0f}%{'*' if far else ' '}"
            print(line)
    print(f"\n{off} rows further than {a.within:.0%} from {a.rates[0]}; {time.monotonic() - t0:.0f} s")
    return off != 0


if __name__ == "__main__":
    sys.exit(main())
