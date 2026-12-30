"""Putting the player, the enemies and the camera where a test wants them; and nothing in view is left out."""
import math, runpy
import pytest
import world
from animation import apart, thumb
from otogi import Game, enter_level, position, take_control
from session import Session, save


def in_level(name, level, **kw):
    g = Game(name, timeout=60, **kw)
    enter_level(g, level)
    take_control(g)
    return g


def test_place_and_enemies(tmp_path):
    s = Session("world", "Forbidden Mansion", pictures=False)
    try:
        g = s.g
        x, y, z = position(g)
        s.place(x + 1500, y + 500, z, math.pi / 2)
        s.step(60)
        now = position(g)
        assert abs(now[0] - x - 1500) < 50 and abs(now[2] - z) < 50 and now[1] < y + 400, "stands there, landed"
        s.step(20, "lup")
        assert math.dist(position(g), now) > 300, "and can walk"
        s.step(40)

        def foe():
            return next((e for e in world.enemies(g) if e.slot == slot), None)

        slot = world.enemies(g)[0].slot
        x, y, z = position(g)
        s.enemy(slot, (x + 3000, y + 300, z), hp=700, hold=True)
        s.step(60)
        assert foe().hp == 700 and foe().behaviour == world.STAND and 2800 < foe().away < 3300, foe()
        s.enemy(slot, hold=False, behaviour=0x12)
        s.step(60)
        assert foe().behaviour == 0x12
        assert s.run_until(f"enemy{slot}.hp < 700", 5) is None

        s.enemy(slot, hp=0)
        s.step(30)
        end = s.state()
        path, bad = save(s, "world_by_test", "placed", [f"enemies == {len(world.enemies(g))}", f"tick == {end['tick']}"], tmp_path)
        assert not bad and foe() is None
        runpy.run_path(str(path))["test_world_by_test"]()
        s = s.replayed(end["tick"])
        assert s.state() == end
    finally:
        s.close()


def test_frozen_camera():
    with in_level("world_camera", "Forbidden Mansion") as g:
        me, foes = position(g), world.enemies(g)
        with pytest.raises(ValueError):
            world.look(g, me, 0)
        with world.frozen(g):
            still = [thumb(f) for f in g.record(10)[2:]]
            assert max(apart(a, b) for a, b in zip(still, still[1:])) < 0.1
            eye, yaw, pitch = world.camera(g)
            world.look(g, eye, yaw, pitch)
            assert apart(still[-1], thumb(g.record(2)[-1])) < 0.5, "the game's own view, set by us"
            world.around(g, me, yaw + math.pi)
            assert apart(still[-1], thumb(g.record(2)[-1])) > 5, "from the other side"
            assert position(g) == me and world.enemies(g) == foes
        g.step(30, "lup")
        assert position(g) != me and world.camera(g)[0] != eye, "the game goes on, with its own camera"


@pytest.mark.parametrize("settings", [{}, {"RECOMP_FOV": "1.4"}, {"RECOMP_WIDESCREEN": "0"}], ids=["16:9", "fov 1.4", "4:3"])
def test_nothing_in_view_is_left_out(settings):
    """Issue #60. All levels: sweep.py."""
    with in_level("world_left_out" + "".join(settings), "Red Sea", env=settings) as g, world.frozen(g):
        eye, yaw, _ = world.camera(g)
        assert world.sweep(g, eye, 12) == []
        world.look(g, eye, yaw - math.pi / 3)
        assert len(world.left_out(g, view=0.4)) > 20, "a view taken for too narrow must show"
