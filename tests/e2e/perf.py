"""Where is the game slow, and did a change make it slower? Always on this PC: numbers from two PCs do not compare.

    python tests/e2e/perf.py tour [--level "Red Sea" ...]     plays every level, then maps it: logs/e2e/perf/report.html
    python tests/e2e/perf.py map logs/frames.csv              the same map of your own play (settings.ini: frame_log = 1)
    python tests/e2e/perf.py bench [--build A] [--against B]  the fixed moments in bench.json: typical and worst 1 % frame
    python tests/e2e/perf.py pick                             takes the last tour's worst moments into bench.json, beside those written out there

A frame's cost is the longest of what its two threads took: the game's (game_ms) and the drawing's (render_ms). At
30 steps a second there are 33 ms for it. Close other heavy programs first; games are measured one at a time.
"""
import argparse, csv, html, json, statistics, sys
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from otogi import LEVELS, ROOT, WINDOWS, Game, enter_level, strip, take_control
from repeat import inputs
from session import parse_inputs

OUT = ROOT / "logs" / "e2e" / "perf"
MOMENTS = Path(__file__).with_name("bench.json")  # [level, inputs, ticks after take_control]; inputs: a number of repeat.py's, or written out
NAMES = {i: n for n, i in LEVELS.items()}
CELL = 2000  # the map's squares, in the game's lengths: a player and a half
TOGETHER = 6  # games started at the same time; they take turns to be measured
WINDOW = 90  # ticks of a benchmark: three seconds
TYPICAL, WORST = (0.10, 0.3), (0.25, 1)  # slower is: by this share, and this many ms. The worst is one frame of 85: it varies by 12 %


def cost(row):
    return max(row["game_ms"], row["render_ms"])


def read(path):
    """A frames.csv -> its rows inside levels."""
    with open(path, newline="") as f:
        rows = [{k: float(v) for k, v in r.items()} for r in csv.DictReader(f) if None not in r.values()]
    return [r for r in rows if r["level"] in NAMES]


def worst(values, share=0.01):
    """The mean of the worst 1 %: one of a hundred frames, at least one."""
    v = sorted(values)
    return statistics.fmean(v[-max(1, round(len(v) * share)):])


def cells(rows):
    """{(column, row): its rows} by where the player stood."""
    out = defaultdict(list)
    for r in rows:
        out[int(r["x"] // CELL), int(r["z"] // CELL)].append(r)
    return out


def spots(rows, n=3, apart=60):
    """The n worst moments, at least `apart` frames from each other: rows. A moment is 5 frames, by their median,
    so that one hiccup of the PC is not a spot."""
    mid = [(statistics.median(cost(r) for r in rows[i - 2:i + 3]), i) for i in range(2, len(rows) - 2)]
    out = []
    for c, i in sorted(mid, reverse=True):
        if all(abs(rows[i]["frame"] - r["frame"]) >= apart for r in out):
            out.append(rows[i] | {"cost": c})
            if len(out) == n:
                break
    return out


# ---- the report

BLUES = "#cce3fd #b6d5f8 #9dc8f7 #84b9f3 #6aabf1 #519ced #338ced #257de0 #2370cd #1b64be #1757ac #0f4a96 #0e3d7e".split()
STYLE = """
:root{color-scheme:light;--bg:#fff;--ink:#191919;--dim:#666;--line:#e4e4e4;--empty:#f4f4f4}
@media(prefers-color-scheme:dark){:root{color-scheme:dark;--bg:#191919;--ink:#efefef;--dim:#9c9c9c;--line:#383838;--empty:#242424}}
body{background:var(--bg);color:var(--ink);font:15px/1.45 system-ui,sans-serif;max-width:1100px;margin:2em auto;padding:0 1em}
h1{font-size:1.5em}h2{font-size:1.15em;margin:2em 0 .4em}p,figcaption{color:var(--dim);max-width:75ch}
table{border-collapse:collapse}td,th{padding:.25em .8em;text-align:right;border-bottom:1px solid var(--line);font-variant-numeric:tabular-nums}
td:first-child,th:first-child{text-align:left}.level{display:flex;gap:2em;flex-wrap:wrap;align-items:start}figure{margin:0}
.map{background:var(--empty)}.map rect{stroke:var(--bg);stroke-width:2}.map rect:hover,.map rect:focus{stroke:var(--ink);outline:none}
.key i{display:inline-block;width:1.1em;height:.8em}#tip{position:fixed;pointer-events:none;background:var(--ink);color:var(--bg);
padding:.3em .6em;border-radius:4px;font-size:13px;display:none;white-space:pre}img{width:426px;max-width:100%;display:block}"""
SCRIPT = """const tip=document.getElementById('tip');
function show(e){const t=e.target.dataset&&e.target.dataset.tip;tip.style.display=t?'block':'none';if(!t)return;tip.textContent=t;
const b=e.target.getBoundingClientRect();tip.style.left=Math.min(b.right+8,innerWidth-tip.offsetWidth-8)+'px';tip.style.top=b.top+'px'}
document.addEventListener('pointerover',show);document.addEventListener('focusin',show)"""


def heatmap(rows, top):
    """The level from above, +z up. A square's colour is its worst frame, on one scale for the whole report."""
    c = cells(rows)
    x0, x1 = min(x for x, _ in c), max(x for x, _ in c)
    z0, z1 = min(z for _, z in c), max(z for _, z in c)
    size = max(4, min(24, 420 // max(x1 - x0 + 1, z1 - z0 + 1)))
    out = [f'<svg class="map" role="img" aria-label="Cost by place" width="{(x1 - x0 + 1) * size}" height="{(z1 - z0 + 1) * size}">']
    for (x, z), rs in sorted(c.items()):
        costs = [cost(r) for r in rs]
        ms = worst(costs)
        shade = BLUES[min(len(BLUES) - 1, int(ms / top * len(BLUES)))]
        tip = f"worst {ms:.1f} ms\ntypical {statistics.median(costs):.1f} ms\n{len(rs)} frames\nx {x * CELL}, z {z * CELL}"
        out.append(f'<rect tabindex="0" x="{(x - x0) * size}" y="{(z1 - z) * size}" width="{size}" height="{size}" fill="{shade}" data-tip="{html.escape(tip)}"/>')
    return "".join(out) + "</svg>"


def report(by_level, path, pictures={}, what=""):
    top = max(worst(cost(r) for r in rows) for rows in by_level.values())
    order = sorted(by_level, key=lambda n: -worst(cost(r) for r in by_level[n]))
    head = "<tr><th>Level<th>Typical ms<th>Worst 1 % ms<th>of it game<th>of it drawing<th>Most draws<th>Frames"
    line = lambda n, rows: (f"<tr><td>{html.escape(n)}<td>{statistics.median(map(cost, rows)):.1f}<td>{worst(map(cost, rows)):.1f}"
                            f"<td>{worst(r['game_ms'] for r in rows):.1f}<td>{worst(r['render_ms'] for r in rows):.1f}<td>{max(r['draws'] for r in rows):.0f}<td>{len(rows)}")
    out = [f"<!doctype html><meta charset=utf-8><title>Frame cost by place</title><style>{STYLE}</style><h1>Frame cost by place</h1>",
           f"<p>{html.escape(what)} A frame has 33 ms at the game's 30 steps a second; every picture between two steps costs its drawing again. "
           "Measured on this PC: compare only with this PC.</p>",
           "<table>", head, *(line(n, by_level[n]) for n in order), "</table>",
           '<p class="key">Squares, worst 1 % of the frames there: 0 ' + "".join(f'<i style="background:{b}"></i>' for b in BLUES) + f" {top:.1f} ms</p>"]
    for n in order:
        rows = by_level[n]
        out += [f'<h2>{html.escape(n)}</h2><div class="level"><figure>{heatmap(rows, top)}<figcaption>From above; a square is {CELL} wide.</figcaption></figure><div>',
                "<table><tr><th>Worst moment<th>ms, median of 5 frames<th>game<th>drawing<th>draws<th>x<th>y<th>z",
                *(f"<tr><td>frame {r['frame']:.0f}<td>{r['cost']:.1f}<td>{r['game_ms']:.1f}<td>{r['render_ms']:.1f}<td>{r['draws']:.0f}<td>{r['x']:.0f}<td>{r['y']:.0f}<td>{r['z']:.0f}" for r in spots(rows)), "</table>"]
        if n in pictures:
            out.append(f'<figure><img alt="{html.escape(n)} at its worst moment" src="{html.escape(Path(pictures[n]).name)}"><figcaption>The worst of them.</figcaption></figure>')
        out.append("</div></div>")
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(out) + f'<div id="tip"></div><script>{SCRIPT}</script>', encoding="utf-8")
    return path


# ---- playing

def exe(build):
    return ROOT / build / "bin" / ("otogi.exe" if WINDOWS else "otogi") if build else None


def in_turns(jobs, ready, measure):
    """Each job's ready(job) at the same time, TOGETHER of them; then measure(job, what ready gave) one by one, with
    nothing else running: a game that waits for its turn stands still."""
    out = []
    for at in range(0, len(jobs), TOGETHER):
        batch = jobs[at:at + TOGETHER]
        with ThreadPoolExecutor(TOGETHER) as ex:
            games = list(ex.map(ready, batch))
        for job, g in zip(batch, games):
            out.append(measure(job, g))
            g.close()
            print(".", end="", flush=True)
    print()
    return out


def logged(g, after):
    """The rows of a running game since tick `after`."""
    g.metrics()  # waits for the last one to be drawn
    return [r for r in read(g.dir / "logs" / "frames.csv") if r["frame"] > after]


def start(level, name, build=None, env={}, log=True):
    g = Game(name, exe=exe(build), timeout=60, env={"RECOMP_FRAME_LOG": "1" if log else None, **env})
    enter_level(g, level)
    take_control(g)
    return g


def tour(levels, ticks, seed, env):
    name = lambda level: f"perf-{level.replace(chr(39), '')}"

    def measure(level, g):
        t0 = g.ticks
        for held, n in inputs(ticks, seed):
            g.step(n, held)
        rows = logged(g, t0)
        for r in rows:
            r["after"] = r["frame"] - t0
        return rows

    rows = dict(zip(levels, in_turns(levels, lambda l: start(l, name(l), env=env), measure)))
    rows = {l: r for l, r in rows.items() if len(r) > 5}

    def picture(level):  # the same game again, up to its worst moment
        with start(level, name(level), env=env, log=False) as g:
            t0, at = g.ticks, int(spots(rows[level], 1)[0]["after"])
            left = at - 1
            for held, n in inputs(ticks, seed):
                g.step(min(n, left), held)
                left -= n
                if left <= 0:
                    return strip(g.record(1, held), OUT / f"{name(level)}.png", cols=1, shrink=4, label=False)

    OUT.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(TOGETHER) as ex:
        pictures = dict(zip(rows, ex.map(picture, rows)))
    (OUT / "tour.json").write_text(json.dumps([dict(level=l, inputs=seed, ticks=ticks, spots=spots(r)) for l, r in rows.items()]))
    return report(rows, OUT / "report.html", pictures, f"Each level played for {ticks / 30:.0f} s from its start, by the same fixed inputs.")


def bench(builds, runs, moments, env):
    """{(moment, build): the median of its `runs` for each tick}. The builds take turns, so that a PC that gets
    warm or busy slows both."""
    jobs = [(m, b, i) for i in range(runs) for m in moments for b in range(len(builds))]

    def ready(job):
        (level, seed, at), b, i = job
        g = start(level, f"bench-{level.replace(chr(39), '')}-{at}-{b}-{i}", builds[b], env)
        g.plan = split(at, seed)
        for held, n in g.plan[0]:
            g.step(n, held)
        return g

    def measure(job, g):
        t0 = g.ticks
        for held, n in g.plan[1]:
            g.step(n, held)
        return [cost(r) for r in logged(g, t0 + 5)]  # the first ones after a wait are slow

    got = defaultdict(list)
    for (m, b, _), costs in zip(jobs, in_turns(jobs, ready, measure)):
        got[tuple(m), b].append(costs)
    return {k: [statistics.median(t) for t in zip(*v)] for k, v in got.items()}


def split(at, seed):
    """The inputs up to tick `at`, and those of the WINDOW after it."""
    parts, now = ([], []), 0
    for held, n in [(held, n) for n, held in parse_inputs(seed)] if isinstance(seed, str) else inputs(at + WINDOW, seed):
        before = max(0, min(n, at - now))
        if before:
            parts[0].append((held, before))
        if n > before:
            parts[1].append((held, n - before))
        now += n
    return parts


def slower(a, b, slack=TYPICAL):
    """Is b slower than a, by more than two runs of one build differ?"""
    return b > a * (1 + slack[0]) and b > a + slack[1]


def main():
    p = argparse.ArgumentParser(formatter_class=argparse.RawDescriptionHelpFormatter, description=__doc__)
    p.add_argument("what", choices=("tour", "map", "bench", "pick"))
    p.add_argument("csv", nargs="?")
    p.add_argument("--level", nargs="+", choices=list(LEVELS), default=list(LEVELS), metavar="NAME")
    p.add_argument("--ticks", type=int, default=600)
    p.add_argument("--inputs", type=int, default=7, help="another number plays other inputs")
    p.add_argument("--build", default="logs/e2e/build")
    p.add_argument("--against", help="the build before the change")
    p.add_argument("--runs", type=int, default=3)
    p.add_argument("--set", nargs="*", default=["scale=2"], metavar="NAME=VALUE", help="settings, as in settings.ini; scale=2 is what players start with")
    a = p.parse_args()
    env = {f"RECOMP_{k.upper()}": v for k, v in (s.split("=") for s in a.set)}
    if a.what == "map":
        by = defaultdict(list)
        for r in read(a.csv or p.error("which frames.csv?")):
            by[NAMES[r["level"]]].append(r)
        by = {n: rows for n, rows in by.items() if len(rows) > 5}
        if not by:
            p.error("no frames inside a level there")
        print(report(by, OUT / "played.html", what=f"From {a.csv}."))
    elif a.what == "tour":
        print(tour(a.level, a.ticks, a.inputs, env))
    elif a.what == "pick":
        worst_first = sorted(json.loads((OUT / "tour.json").read_text()), key=lambda t: -t["spots"][0]["cost"])
        written = [m for m in json.loads(MOMENTS.read_text()) if isinstance(m[1], str)] if MOMENTS.exists() else []
        picked = [[t["level"], t["inputs"], max(0, int(t["spots"][0]["after"]) - WINDOW // 2)] for t in worst_first[:6]]
        MOMENTS.write_text("[\n" + ",\n".join("  " + json.dumps(m) for m in picked + written) + "\n]\n", newline="\n")
        print(MOMENTS.read_text())
    else:
        builds = [b for b in (a.against, a.build) if b]
        moments = [m for m in json.loads(MOMENTS.read_text()) if m[0] in a.level]
        got, bad = bench(builds, a.runs, moments, env), 0
        for m in moments:
            line, was = f"{m[0]:18} at {m[2]:4}", None
            for b in range(len(builds)):
                typical, high = statistics.median(got[tuple(m), b]), worst(got[tuple(m), b])
                line += f"   typical {typical:5.2f}  worst 1 % {high:5.2f} ms"
                if was and (slower(was[0], typical) or slower(was[1], high, WORST)):
                    line += "  SLOWER"
                    bad += 1
                was = typical, high
            print(line)
        if a.against:
            print(f"left {a.against}, right {a.build}: {bad} of {len(moments)} slower")
        return bad


if __name__ == "__main__":
    sys.exit(bool(main()))
