"""The game's own menus: every item reachable and leading where it says, Back, the right level."""
import struct
import pytest
from menus import STAGE_ITEMS, item, items, pick, press, question, screen, to_hub, to_title_menu, where
from otogi import EXIT, HP, STAGE, LEVELS, Game, enter_level, live, take_control

# Screen -> item -> the screen it opens, or part of what it asks. For a new game's first visit.
LEADS_TO = {
    "Main Menu": {"Stage": "Next Stage", "Equip": "Equip", "Shop": "Shop", "Cleared Stages": None, "Options": "Options"},
    "Next Stage": {"Start": "?Purify this area", "Creatures": "Creatures"},
    "Equip": {"Weapons": "Weapons", "Magic": "?no spells", "Accessories": "?no accessories"},
    "Shop": {"Weapons": "?Buy", "Magic": "?Buy", "Accessories": "?Buy", "Repair": "Repair"},
    "Options": {"Save": "Save", "Load": "Load", "Configuration": "Configuration", "Controller Config": "Controller Config", "Give Up": "?Return to the Title"},
}
STAGE_ASKS = {"Restart Stage": "from the beginning", "Back to Main Menu": "Return to the Main Menu", "Retire": "Return to the Title"}


@pytest.fixture
def g(request):
    keys = "keyboard" in request.node.name
    with Game(request.node.name, pictures=keys, timeout=30) as g:
        g.by_keyboard = keys
        yield g


def goes_round(g, names):
    """Down visits every item in order and comes back to the first; Up the other way."""
    first = item(g)
    for button, order in ("down", names[1:] + names[:1]), ("up", names[:0:-1] + names[:1]):
        seen = []
        for want in order:
            press(g, button, item=want)
            seen.append(item(g))
        assert seen == order and item(g) == first


def walk(g, at):
    leads = LEADS_TO[at]
    assert items(g) == list(leads) and item(g) == list(leads)[0]
    goes_round(g, list(leads))
    for name, to in leads.items():
        while item(g) != name:
            press(g, "down")
        if to is None:  # cannot be picked yet: nothing happens
            press(g, "a")
            assert where(g) == (at, name, None)
        elif to[0] == "?":
            press(g, "a", question=to[1:])
            press(g, "b" if "【β】" in question(g) else "a", screen=at, item=name, question=None)
        else:
            press(g, "a", screen=to)
            if to == "Shop":
                press(g, "a", question="Buy")  # the Princess speaks first on the first visit: skipped
                press(g, "b", question=None)
            if to in LEADS_TO:
                walk(g, to)
            press(g, "b", screen=at, item=name)


@pytest.mark.parametrize("by", ["pad", "keyboard"])
def test_every_page_and_back(g, by):
    to_hub(g)
    walk(g, "Main Menu")


@pytest.mark.parametrize("menu", ["pause", "game over"])
def test_leaving_a_level(g, menu):
    """Each item asks first; No keeps the menu, Yes does it."""
    level = "Forbidden Mansion"
    enter_level(g, level)
    for leads_to, name in zip((None, "Main Menu", "title"), STAGE_ITEMS):
        take_control(g)
        if menu == "pause":
            press(g, "start", screen=menu, item=STAGE_ITEMS[0])
        else:
            g.write(HP, struct.pack("<f", 0))
            g.run_until(lambda g: screen(g) == menu, 400)
            g.step(30)
        goes_round(g, list(STAGE_ITEMS))
        while item(g) != name:
            press(g, "down")
        press(g, "a", question=STAGE_ASKS[name])
        press(g, "b", screen=menu, item=name, question=None)
        press(g, "a", question=STAGE_ASKS[name])
        press(g, "a", question=None)
        if leads_to:
            g.run_until(lambda g: screen(g) == leads_to, 900)
        if leads_to == "Main Menu":  # and in again, for the last item
            g.step(60)
            pick(g, "Stage", "Start")
            press(g, "a")
        if leads_to != "title":
            g.run_until(lambda g: live(g) and g.f32(HP) > 0, 1800)  # the dead one's level still counts as live
            assert g.state()["level"] == level


def all_cleared(g):
    for i in range(29):  # the stage records (src/cheats.zig)
        at = 0x1D2C88 + i * 0x3C + 0x18
        g.write(at, struct.pack("<I", g.u32(at) | 1))
    g.write(STAGE, struct.pack("<I", LEVELS["In the Heavens"]))


@pytest.mark.parametrize("level,moves", [("Mountain Gates", "down"), ("The Green Cave", "down down down down right"), ("Bamboo Thicket", "down up")])
def test_cleared_stages_loads_the_level_it_shows(g, level, moves):
    to_hub(g, all_cleared)
    assert pick(g, "Cleared Stages") == "Cleared Stages"
    for m in moves.split():
        press(g, m)
    assert item(g) == level
    press(g, "a", item="Start")
    press(g, "a", question="original state")
    press(g, "a", question=None)
    g.run_until(live, 1800)
    assert g.state()["level"] == level


def test_new_game_save_and_load(g):
    """Also issue #14: leaving the save screen for the title again and again ended in a disc error."""
    to_title_menu(g)
    assert where(g) == ("title menu", "New Game", None)
    for _ in range(8):
        press(g, "a", screen="Save", item=1, ticks=300)
        press(g, "b", screen="title menu", ticks=300)
        g.step(160)
    press(g, "a", screen="Save", ticks=300)
    press(g, "down", item=2)
    press(g, "a", question="Create a new save")
    press(g, "a", question=None, ticks=600)
    for _ in range(60):  # the story's opening
        g.step(4, "a")
        g.step(26)
        if live(g):
            break
    assert g.state()["level"] == "Bamboo Thicket"
    # Slot 2 is there from the title now, and opens the menu between stages or the level.
    take_control(g)
    g.write(EXIT, struct.pack("<Iff", 1, 0, 0))
    g.run_until(lambda g: screen(g) == "Main Menu", 900)
    g.step(60)
    pick(g, "Options", "Give Up")
    press(g, "a", question=None)
    g.run_until(lambda g: screen(g) == "title", 900)
    g.step(120)
    press(g, "start", screen="title menu", ticks=300)
    g.step(160)
    assert item(g) == "Load Game"
    press(g, "a", screen="Load", ticks=300)
    press(g, "down", item=2)
    press(g, "a")
    if question(g):
        press(g, "a", question=None)
    g.run_until(lambda g: screen(g) == "Main Menu" or live(g), 1800)
