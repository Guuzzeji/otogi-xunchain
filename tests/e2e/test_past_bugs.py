"""Bugs players reported, each at a moment that shows it. Every one of these fails with its fix taken out."""
import math, statistics, struct
import pytest
import perf, world
from otogi import Game, enter_level, take_control


def pixels(f, x0, y0, x1, y1):
    """Rows of (red, green, blue) of a part of the picture."""
    d = f.read_bytes()
    w, h = struct.unpack_from("<ii", d, 18)
    for y in range(y0, y1):
        row = d[54 + ((h - 1 - y) * w + x0) * 4:][:(x1 - x0) * 4]
        yield list(zip(row[2::4], row[1::4], row[0::4]))


@pytest.fixture
def g(request):
    with Game(request.node.name, timeout=60, env=getattr(request, "param", {})) as g:
        yield g


def test_path_stays_grass(g):
    """Issue #14: Forbidden Mansion's path flipped to a square of dirt as the camera turned."""
    enter_level(g, "Forbidden Mansion")
    take_control(g)
    with world.frozen(g):
        world.look(g, world.camera(g)[0], 2 * math.pi * 23 / 24, 0.35)
        f, = g.record(1)
    step = biggest_step(f)
    assert step < 2.5, f"an edge across the ground: {step:.1f}"


def biggest_step(f):
    """Of how red the ground is, from one stretch of the rows below the horizon to the next, across the dirt's edge."""
    rows = list(pixels(f, 300, 330, 600, 370))
    red = [statistics.fmean(p[0] - p[1] for r in rows for p in r[x:x + 30]) for x in range(0, 300, 30)]
    return max(b - a for a, b in zip(red, red[1:]))


def test_crimson_king_has_a_red_mane(g):
    """Issues #14 and #41: it was dark blue, or black, from Palace of Gold's opening on."""
    enter_level(g, "Palace of Gold")
    g.step(1719)
    f, = g.record(1)
    red = sum(r > 200 and v < 40 and b < 40 for row in pixels(f, 380, 130, 510, 215) for r, v, b in row)
    assert red > 2000, f"{red} red pixels where the mane is"


def test_waterfalls_are_not_stretched(g):
    """Issue #42: The Green Cave's falls were a few pixels pulled into stripes from top to bottom."""
    enter_level(g, "The Green Cave")
    g.step(1304)
    f, = g.record(1)
    rows = list(pixels(f, 95, 170, 160, 260))  # the nearest fall
    down = statistics.fmean(abs(p[1] - q[1]) for a, b in zip(rows, rows[1:]) for p, q in zip(a, b))
    across = statistics.fmean(abs(p[1] - q[1]) for r in rows for p, q in zip(r, r[1:]))
    assert down > across * 0.65, f"stripes: {down:.1f} from row to row, {across:.1f} from column to column"


@pytest.mark.parametrize("g", [{"RECOMP_SCALE": "2", "RECOMP_FRAME_LOG": "1"}], indirect=True, ids=["d3d11"])
def test_dash_attack_is_not_slow(g):
    """Issue #41: with Direct3D 11 every picture of a dash attack took 6 to 13 ms longer to draw."""
    enter_level(g, "Bamboo Thicket")
    take_control(g)
    g.step(60)
    dash = g.ticks
    for _ in range(3):
        g.step(3, "rt+lup")
        g.step(4, "rt+lup+b")
        g.step(33, "lup")
    ms = {int(r["frame"]): r["render_ms"] for r in perf.logged(g, dash - 50)}
    stands = statistics.median(ms[t] for t in ms if t <= dash)
    dashes = statistics.median(sorted(ms[t] for t in ms if t > dash)[-30:])  # of 120: the attacks
    assert dashes < stands * 2.5 + 2, f"drawing takes {stands:.1f} ms standing, {dashes:.1f} ms in a dash attack"
