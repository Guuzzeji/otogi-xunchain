"""What the menus show, read from the game: the game's own, and ours (F1, F10).

    screen(g)          "Main Menu", "Save", "pause", "playing", ...; None while it changes
    items(g)           ["Stage", "Equip", ...]; item(g) is the one the cursor is on
    question(g)        "Purify this area?\nYou may purchase items first.", or None
    press(g, "a", screen="Save")   and wait for it; pick(g, "Options", "Save") by names
    ours(g)            what our F1 and F10 menus show, element by element
"""
import struct
from collections import namedtuple
from otogi import EXIT, enter_level, take_control

# Where the frame was asked for (Game.drawn_by) tells the screen: each has a loop of its own.
LOOPS = {0xCECFE: "logos", 0xCED7A: "logos", 0xCEDE8: "logos", 0xCEE2F: "trailer", 0xD3D68: "title", 0xD3737: "title menu",
         0xB6971: "menu", 0xB0046: "question", 0xC4DB8: "saving", 0xD01D1: "loading", 0xD0012: "loading",
         0x1BD02: "story", 0x15287: "playing", 0xB2114: "game over"}
PAUSED = 0x1D80E0  # u8
STAGE_ITEMS = ("Restart Stage", "Back to Main Menu", "Retire")
CURSOR = {"pause": 0x13EC284, "game over": 0x13DACD0}  # u32, an index into STAGE_ITEMS
TITLE_ITEMS, TITLE_CURSOR = ("New Game", "Load Game"), 0x1C  # u32 on the stack; Load Game only with a save

# The words of the menu between stages, 27 u32 each: id, the text's address (UTF-16), x, y,
# width, line height, size, alignment, ARGB colour. The screen is the one its title names.
WORDS, WORD_N = 0x13DAD00, 64
SLOT_ROWS = {"Save": 0x7168CC, "Load": 0x716A38}  # u32: the cursor on the 3 rows on show
SLOT_TOP = 0x13EBC94  # u32: the first row's slot
BOX, BOX_TEXT = 0x13D9B10, 0x13D9B40  # u32: a question is up; its words (UTF-16)
Word = namedtuple("Word", "id text x y alpha")


def words(g, x=None):
    """All, or those at x (faster: each text is a read of its own)."""
    out = []
    for w in struct.iter_unpack("<27I", g.read(WORDS, WORD_N * 108)):
        if w[0] and 0x10000 < w[1] < 0x3FF0000:
            at = struct.unpack("<2f", struct.pack("<2I", *w[2:4]))
            if x and at[0] not in x:
                continue
            text = g.read(w[1], 160).decode("utf-16-le", "replace").split("\0")[0]
            out.append(Word(w[0], text, *at, w[8] >> 24))
    return out


def _latin(t):
    return t.strip() and all(ord(c) < 0x2000 for c in t)


def screen(g):
    name = LOOPS.get(g.drawn_by()[0])
    if name == "playing" and g.read(PAUSED, 1) != b"\0":
        return "pause"
    if name == "menu":  # the big title, top left; two of them share the stage page
        return next((w.text for w in words(g, (24, 34)) if w.y == 69 and w.alpha == 255 and _latin(w.text)), None)
    return name


def question(g):
    if g.u32(BOX) == 0:
        return None
    return g.read(BOX_TEXT, 600).decode("utf-16-le", "replace").split("\0")[0].strip()


def items(g):
    s = screen(g)
    if s in CURSOR:
        return list(STAGE_ITEMS)
    return [w.text for w in sorted(words(g, (40,)), key=lambda w: w.y) if _latin(w.text)] if LOOPS.get(g.drawn_by()[0]) == "menu" else []


def item(g):
    """What the cursor is on: an item of the list, on Save and Load a slot number from 1, on a grid
    what the help at the top right says first (a level, a weapon)."""
    s = screen(g)
    if s == "title menu":
        return TITLE_ITEMS[g.u32(g.drawn_by()[1] + TITLE_CURSOR)]
    if s in CURSOR:
        return STAGE_ITEMS[g.u32(CURSOR[s])]
    if s in SLOT_ROWS:
        return g.u32(SLOT_ROWS[s]) + g.u32(SLOT_TOP) + 1
    rows = items(g)
    # The item's own line lights up unless it cannot be picked; its help, top right, always does.
    lit = [w for w in words(g, (40, 616)) if w.alpha == 255 and _latin(w.text)]
    name = next((w.text for w in lit if w.x == 40), None) or next((w.text for w in lit if (w.x, w.y) == (616, 80)), None)
    return next((r for r in rows if name and r.startswith(name)), None if rows else name and name.split("\n")[0])


def where(g):
    return screen(g), item(g), question(g)


def tap(g, button, ticks=3):
    """Hold a button of the pad, or its key if g.by_keyboard."""
    if not getattr(g, "by_keyboard", False):
        return g.step(ticks, button)
    g.key(KEYS[GAME_KEYS[button]], True)
    g.step(ticks)
    g.key(KEYS[GAME_KEYS[button]], False)


def press(g, button, ticks=300, **want):
    """Tap a button and wait for screen=, item= or question= (part of its words; None: none is up).
    A screen that fades in ignores buttons, some for a second: as long as nothing at all has
    changed it taps again every 80 ticks, as a player would.
    Without any, for something to change (60 ticks at most) and then stay for 10."""
    before = where(g)
    tap(g, button)
    if want:
        def there(g):
            now = dict(zip(("screen", "item", "question"), where(g)))
            return all(v in (now[k] or "") if k == "question" and v else now[k] == v for k, v in want.items())
        for n in range(1, ticks + 1):
            if there(g):
                break
            if n % 80 == 0 and where(g) == before:
                tap(g, button)
            else:
                g.step(1)
        else:
            raise AssertionError(f"{button} did not lead to {want} in {ticks} ticks: {where(g)}")
    else:
        was, same = where(g), 0
        for n in range(ticks):
            g.step(1)
            now = where(g)
            same = same + 1 if now == was and now[0] and (now != before or n > 60) else 0
            was = now
            if same == 10:
                break
    g.step(12)  # the button up in between, and the pause menu opens deaf


def pick(g, *names):
    """Move to each item in turn and press A; the last screen it leads to."""
    for name in names:
        for _ in range(len(items(g)) + 2):
            if item(g) == name:
                break
            press(g, "down")
        assert item(g) == name, f"no {name!r} on {screen(g)}: {items(g)}"
        press(g, "a")
    return screen(g)


def to_title_menu(g):
    g.step(400)
    g.step(4, "start")
    g.step(160)  # its opening animation takes no buttons


def to_hub(g, before=lambda g: None):
    """New Game, then out of the first level. before(g): changes made in the level, which the hub starts with."""
    enter_level(g, "Bamboo Thicket")
    take_control(g)
    before(g)
    g.write(EXIT, struct.pack("<Iff", 1, 0, 0))
    g.run_until(lambda g: screen(g) == "Main Menu", 900)
    g.step(60)  # it fades in deaf, this once


# ── Our menus ──

# SDL scancodes
KEYS = {**{c: 4 + i for i, c in enumerate("abcdefghijklmnopqrstuvwxyz")}, "enter": 40, "esc": 41, "backspace": 42, "tab": 43, "space": 44,
        **{f"f{n}": 57 + n for n in range(1, 13)}, "right": 79, "left": 80, "down": 81, "up": 82, "lctrl": 224, "lshift": 225}
# The game's buttons on the keyboard, as they are by default (setup/logic.zig, controls).
GAME_KEYS = dict(a="z", b="x", x="c", y="v", start="enter", back="backspace", up="up", down="down", left="left", right="right")
MENUS = "pause", "debug"  # F10 and the metrics overlay, F1


class Element(namedtuple("Element", "menu id tag classes box clip wider stop focus text")):
    """box, clip: x, y, w, h in the window's pixels; clip is what it may show in. wider: px
    its content sticks out of it. stop: takes the focus. focus: 1, or 2 with the ring drawn."""
    @property
    def shown(self):
        """How much of its height and width can be seen, 0 to 1."""
        x, y, w, h = self.box
        cx, cy, cw, ch = self.clip
        seen = max(0, min(x + w, cx + cw) - max(x, cx)) * max(0, min(y + h, cy + ch) - max(y, cy))
        return seen / (w * h) if w > 0 and h > 0 else 0


def ours(g, picture=False):
    out = []
    for line in g.menus(picture).splitlines():
        m, ident, tag, classes, box, clip, wider, stop, focus, text = line.split("\t", 9)
        out.append(Element(MENUS[int(m)], ident, tag, classes, tuple(map(int, box.split())), tuple(map(int, clip.split())), int(wider), stop == "1", int(focus), text))
    return out


def key(g, name):
    """Press and let go a key: our menus, else the game's (which looks once a tick: hold it with
    g.key and step)."""
    g.key(KEYS[name], True)
    g.key(KEYS[name], False)


def focused(g):
    return next((e for e in ours(g) if e.focus and e.stop), None)


def click(g, ident):
    """The mouse on the element with this id, or with this text."""
    found = [e for e in ours(g) if ident in (e.id, e.text) and e.shown > 0]
    if not found:
        raise ValueError(f"nothing called {ident!r} is shown")
    e = found[-1]
    g.click(e.box[0] + e.box[2] // 2, e.box[1] + e.box[3] // 2)
