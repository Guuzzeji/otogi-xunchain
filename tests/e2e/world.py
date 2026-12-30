"""Put things where a test needs them, in a level: the player, the enemies, the camera.

    place(g, x, y, z, yaw)     the player there; they drop to the ground
    enemies(g)                 [Enemy(slot, hp, x, y, z, yaw, away, behaviour, action), ...]
    move(g, slot, x, y, z)     hurt(g, slot, 0)   behave(g, slot, 0x11)   hold(g, slot)   release(g[, slot])
    with frozen(g):            the world stands still, without the pause menu or the on-screen display
        look(g, eye, yaw, pitch)     a free camera; around(g, target, yaw, ...) looks at a point
        left_out(g)                  what is in view and yet not drawn

Yaw 0 looks along +z and grows towards +x; pitch grows downwards; both radians. Lengths are the game's: the
player is some 1,300 tall. docs/notes/core-game/player-enemies-camera.md says how it was found.
"""
import math, struct
from collections import namedtuple
from contextlib import contextmanager
from otogi import position

BODY = 0x13C9230  # 3 f32: where the player is; POS is only made from it
PLAYER_YAW = 0x13D3AD8  # f32, half a turn from the way they face
STILL = 0x1D80E1  # u8: not 0: the stage loop skips everything that moves the world
HUD = 0x1D80E3  # u8: 0 hides the on-screen display
CAMERA = 0x1386AB0  # +4 eye, +0x10 pitch and yaw, +0x40 right, up, forward, +0x70 the view matrix
FOE, FOE_SIZE, FOE_MAX = 0x1388690, 0xDE0, 64
FOE_HP, FOE_ACTION, FOE_AI, FOE_AWAY, FOE_POS, FOE_YAW = 0x8, 0x38, 0x129, 0xD4, 0x1F0, 0x200
WIDE = 2.9  # radians, for Game.cull_fov: nothing is beside such a view
STAND = 0x0D  # the behaviour of one that waits
Enemy = namedtuple("Enemy", "slot hp x y z yaw away behaviour action")


def f32(*v):
    return struct.pack(f"<{len(v)}f", *v)


def place(g, x, y, z, yaw=None, ticks=90):
    """The player there, after `ticks` of falling and landing -> where they ended up."""
    g.write(BODY, f32(x, y, z))
    if yaw is not None:
        g.write(PLAYER_YAW, f32(math.remainder(yaw + math.pi, 2 * math.pi)))
    if ticks:
        g.step(ticks)
    return position(g)


def enemies(g):
    out, raw = [], g.read(FOE, FOE_SIZE * FOE_MAX)
    for slot in range(FOE_MAX):
        r = raw[slot * FOE_SIZE:][:FOE_SIZE]
        hp, = struct.unpack_from("<i", r, FOE_HP)
        x, y, z = struct.unpack_from("<3f", r, FOE_POS)
        if hp > 0 and (x or y or z):
            out.append(Enemy(slot, hp, x, y, z, *struct.unpack_from("<f", r, FOE_YAW), *struct.unpack_from("<f", r, FOE_AWAY),
                             r[FOE_AI], struct.unpack_from("<H", r, FOE_ACTION)[0]))
    return out


def _foe(slot):
    if not 0 <= slot < FOE_MAX:
        raise ValueError(f"enemies are 0 to {FOE_MAX - 1}")
    return FOE + slot * FOE_SIZE


def move(g, slot, x, y, z):
    g.write(_foe(slot) + FOE_POS, f32(x, y, z))


def hurt(g, slot, hp):
    """Its health; 0 kills it."""
    g.write(_foe(slot) + FOE_HP, struct.pack("<i", hp))


def behave(g, slot, behaviour):
    """What sub_00046CF0 does to switch: 0x11 comes for the player, 0x12 closes in to attack, 0x0D stands. They
    differ from one kind to another, and it goes on from there by itself."""
    at = _foe(slot)
    g.write(at + FOE_AI, bytes([behaviour]) + g.read(at + FOE_AI, 1))
    g.write(at + 0xB8, bytes(4))
    g.write(at + 0xCC, bytes(4))
    g.write(at + 0x10, bytes(16))


def hold(g, slot):
    """It stands where it is, doing nothing, until release()."""
    at = _foe(slot)
    g.held[at + FOE_POS] = g.read(at + FOE_POS, 12)
    g.held[at + FOE_AI] = bytes([STAND])


def release(g, slot=None):
    """Let go of one, or of all."""
    for at in list(g.held) if slot is None else (_foe(slot) + FOE_POS, _foe(slot) + FOE_AI):
        g.held.pop(at, None)


@contextmanager
def frozen(g):
    still(g, True)
    try:
        yield
    finally:
        still(g, False)


def still(g, on):
    """The camera goes back to the game's own when the world goes on."""
    g.write(STILL, bytes([on]))
    g.write(HUD, bytes([not on]))


def camera(g):
    """(eye, yaw, pitch)"""
    x, y, z, pitch, yaw = struct.unpack("<5f", g.read(CAMERA + 4, 20))
    return (x, y, z), yaw, pitch


def look(g, eye, yaw, pitch=0.0):
    """The camera there, as sub_00012620 sets it up, from the next tick. Only while the world stands still."""
    if g.read(STILL, 1) == b"\0":
        raise ValueError("the game moves its camera itself: freeze the world first")
    cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
    axes = (cy, 0, -sy), (sy * sp, cp, cy * sp), (sy * cp, -sp, cy * cp)  # right, up, forward
    rows = [(*row, 0) for row in zip(*axes)] + [(*(-sum(a * e for a, e in zip(axis, eye)) for axis in axes), 1)]
    g.write(CAMERA + 4, f32(*eye, pitch, yaw))
    g.write(CAMERA + 0x40, f32(*(v for axis in axes for v in axis)))
    g.write(CAMERA + 0x70, f32(*(v for row in rows for v in row)))


def around(g, target, yaw, pitch=0.25, away=4000):
    """Look at a point from `away`, the way yaw and pitch say."""
    x, y, z = target
    look(g, (x - away * math.sin(yaw) * math.cos(pitch), y + away * math.sin(pitch), z - away * math.cos(yaw) * math.cos(pitch)), yaw, pitch)


def left_out(g, step=3, slack=24, view=0):
    """[(x, y)] of the picture, every `step` pixels, where something in view is not drawn.

    The game skips what its own test finds outside the view. With that test opened wide the picture must stay
    the same. What moves by itself even now (subtitles, water) is told by a third picture, drawn as the first.
    `view` narrows the test first (Game.cull_fov), to see something left out."""
    three = []
    try:
        for fov in (view, WIDE, view):
            g.cull_fov(fov)
            f, = g.record(1)
            three.append(f.read_bytes())
    finally:
        g.cull_fov()
    a, b, again = three
    if a == b:
        return []
    w, h = struct.unpack_from("<ii", a, 18)
    out = []
    for y in range(0, h, step):
        at = 54 + (h - 1 - y) * w * 4
        for x in range(0, w, step):
            i = at + x * 4
            if a[i:i + 3] == again[i:i + 3] and max(abs(p - q) for p, q in zip(a[i:i + 3], b[i:i + 3])) > slack:
                out.append((x, y))
    return out


def sweep(g, eye, turns=24, pitch=0.0, least=5):
    """Turn once around at `eye` -> [(yaw, left_out points)] of the directions that leave something out,
    at least `least` points of it: single ones come and go with far grass."""
    out = []
    for k in range(turns):
        yaw = 2 * math.pi * k / turns
        look(g, eye, yaw, pitch)
        if len(points := left_out(g)) >= least:
            out.append((yaw, points))
    return out
