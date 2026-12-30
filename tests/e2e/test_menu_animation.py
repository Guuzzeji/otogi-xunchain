"""Menu transitions, every tick of them: nothing stands still or jumps, and they look as approved."""
import pytest
from animation import apart, changed, edges, frozen, steps, thumb, uneven
from menus import screen, to_hub, to_title_menu
from otogi import Game

WIDE, NARROW, DECK = {}, {"RECOMP_WIDESCREEN": "0"}, {"RECOMP_HARNESS_SIZE": "1280x800"}


@pytest.fixture
def g(request):
    with Game(request.node.name, timeout=60, env=request.param) as g:
        yield g
        for f in (g.dir / "logs").glob("shot_*.bmp"):  # 1.6 MB each
            f.unlink()


def good(shots, per_tick, name):
    ticks = shots[per_tick - 1::per_tick]
    assert not frozen(ticks), "nothing moves"
    assert not uneven(shots, per_tick), "in-between frames that are not in between"
    assert not (c := changed(ticks, name)), f"not as approved (logs/e2e/approved): {c}"


@pytest.mark.parametrize("g", [WIDE, NARROW, DECK], indirect=True, ids=["16-9", "4-3", "deck"])
def test_title_to_menu_to_saves(g, request):
    """With pictures in between, as at 120 fps."""
    look = request.node.callspec.id
    per_tick = 1 if look == "deck" else 4  # 4 MB a picture there
    g.step(400)
    good(g.record(60, "start", per_tick), per_tick, f"title-{look}")
    g.step(104)
    good(g.record(40, "a", per_tick), per_tick, f"title-menu-{look}")
    g.run_until(lambda g: screen(g) == "Save", 300)


@pytest.mark.parametrize("g", [WIDE, NARROW], indirect=True, ids=["16-9", "4-3"])
def test_pages_between_stages(g, request):
    look = request.node.callspec.id
    to_hub(g)
    for n, button in enumerate(("a", "b", "down", "a", "b", "up", "up", "a")):
        g.step(2, button)
        good(g.record(38), 1, f"pages-{n}-{look}")


@pytest.mark.parametrize("g", [WIDE, NARROW], indirect=True, ids=["16-9", "4-3"])
def test_title_ripple(g, request):
    """Issue #16: choosing New Game sends a ripple over the screen. It was not drawn at all."""
    to_title_menu(g)
    g.step(20)
    s = g.record(30, "a")
    assert max(apart(thumb(s[0]), thumb(f)) for f in s[1:10]) > 2
    cols = steps(s[24], 200, 420)[8:-8]
    cut = max(cols) >= 24 and cols.index(max(cols)) + 9
    if request.node.callspec.id == "16-9":
        assert 744 <= cut <= 747, "fixed? Then take this known bug out"
        pytest.xfail("16:9: the ripple is cut off at the 4:3 picture's right edge while it grows")
    assert not cut, f"a cut at column {cut}"


@pytest.mark.parametrize("g", [{"RECOMP_NO_MOVIE": None}], indirect=True, ids=["16-9"])
def test_trailer_sides_are_clean(g):
    """Issue #9: left alone, the title plays the trailer, 4:3 with black sides. They had smeared lines."""
    g.step(1560)
    shots = g.record(200, every=20)
    for f in shots[5:]:  # past the first scene's dark sides
        first, last, w = edges(f)
        assert w == 853 and 105 <= first <= 112 and 740 <= last <= 747, (f.name, first, last)
    assert not frozen(shots, 2)
    g.step(3, "start")
    g.run_until(lambda g: screen(g) == "title", 300)
