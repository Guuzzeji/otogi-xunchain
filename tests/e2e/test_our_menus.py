"""Our own menus over the game: F10 (pause and settings) and F1 (debug)."""
import pytest
from menus import click, focused, key, ours
from otogi import Game

SIZES = ["640x480", "1280x800", "1920x1080"]  # the smallest, the Steam Deck, a common one


@pytest.fixture
def g(request):
    size = getattr(request, "param", "1280x800")
    with Game(request.node.name, timeout=30, env={"RECOMP_HARNESS_SIZE": size}) as g:
        g.step(300)  # past the logos
        yield g


def by_id(g, menu=None):
    return {e.id: e for e in ours(g) if e.id and menu in (None, e.menu)}


def look(g, at):
    """Nothing on show sticks out of its box or the window, and the focus is drawn."""
    all_ = ours(g)
    window = next(e.box for e in all_ if e.id == "page")
    for e in all_:
        if not e.text or e.box[2] == 0:
            continue
        x, y, w, h = e.box
        cx, cy, cw, ch = e.clip  # wider: a few px are only a centred label touching its key cap
        assert x >= cx and x + w <= cx + cw, f"{at}: {e.text!r} is cut off at the side: {e}"
        room = 10 if {"kc", "ka"} & set(e.classes.split()) else 3  # the keyboard's caps have a margin around the words
        assert e.wider <= room, f"{at}: {e.text!r} does not fit its box: {e}"
        if e.clip == window:  # else in the list, which scrolls
            assert e.shown == 1, f"{at}: {e.text!r} is not all on screen: {e}"
    f = focused(g)
    assert f, f"{at}: nothing has the focus: {[e for e in all_ if e.focus]}, {len(all_)} elements"
    assert f.focus == 2 and f.shown == 1, f"{at}: the focus cannot be seen: {f}"
    return f


def explore(g, tap, at, stops):
    """Go wherever the focus can go, from where it is, until all of `stops` were visited."""
    name = lambda e: e.id or e.text
    here, ways, turns = name(look(g, at)), {}, ("right", "down", "left", "up")
    while not stops <= set(ways) | {here}:
        # The nearest control with a direction not tried yet, through the ways known.
        queue, came = [here], {here: None}
        ways.setdefault(here, {})
        while queue and len(ways.get(queue[0], {})) == 4:
            for d, n in ways[queue[0]].items():
                if n not in came:
                    came[n] = queue[0], d
                    queue.append(n)
            queue.pop(0)
        if not queue:
            return stops - set(ways)
        path, n = [], queue[0]
        while came[n]:
            n, d = came[n]
            path.insert(0, d)
        path.append(next(d for d in turns if d not in ways.get(queue[0], {})))
        for d in path:
            tap(d)
            to = name(look(g, at))
            ways.setdefault(here, {})[d] = to
            here = to
    return set()


@pytest.mark.parametrize("g,by", [("1280x800", "pad"), *((s, "keys") for s in SIZES)], indirect=["g"])
def test_settings_every_control_reachable(g, by):
    """Every control of every tab can be reached without a mouse, always in view with its focus ring."""
    def tap(what):
        if by == "keys":
            return key(g, dict(a="enter", b="esc", white="e").get(what, what))
        g.menu_pad(what)
        g.menu_pad()

    if by == "keys":
        key(g, "f10")
    else:
        g.menu_pad("start+back")
        g.menu_pad()
    assert look(g, "main").id == "b-resume"
    tap("down")
    assert look(g, "main").id == "b-settings"
    tap("a")
    tabs = [e.id for e in ours(g) if "tab" in e.classes.split()]
    assert len(tabs) == 6
    for tab in tabs:
        now = ours(g)
        assert [e.id for e in now if {"tab", "on"} <= set(e.classes.split())] == [tab]
        missed = explore(g, tap, tab, {e.id or e.text for e in now if e.stop})
        assert not missed, f"{tab}: no way to {missed}"
        tap("white")  # RB, or E
    tap("b")
    assert look(g, "main").id == "b-settings"
    tap("b")
    assert not ours(g)
    g.step(5)  # the game goes on


def test_settings_change_is_saved(g):
    key(g, "f10")
    click(g, "Settings")
    click(g, "opt-scale-3")
    assert "on" in by_id(g)["opt-scale-3"].classes.split()
    assert "scale = 3" in (g.dir / "settings.ini").read_text(encoding="utf-8")


def test_quit_asks_first(g):
    key(g, "f10")
    click(g, "Quit to desktop")
    assert look(g, "quit").id == "b-no"
    key(g, "enter")
    assert look(g, "main").id == "b-desktop"


def test_debug_tabs_and_step(g):
    """The Cheats and Memory tabs did not open: the settings page took their clicks."""
    key(g, "f1")
    for tab in ("cheats", "memory", "render"):
        click(g, f"tab-{tab}")
        assert "on" in by_id(g)[f"tab-{tab}"].classes.split()
        assert "shown" in by_id(g)[f"page-{tab}"].classes.split()
    key(g, "f1")
    assert not ours(g)
    g.step(5)


def test_game_does_not_hear_the_menu(g):
    """Keys that move in F10 must not reach the game behind it."""
    from menus import screen
    g.step(100)
    assert screen(g) == "title"
    key(g, "f10")
    key(g, "down")
    key(g, "up")
    key(g, "enter")  # Resume; Start to the game
    assert not ours(g)
    g.step(150)
    assert screen(g) == "title"
