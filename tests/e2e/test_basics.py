"""The basics of play. python tests/e2e/run.py runs these on Windows and in WSL."""
import struct
import pytest
from otogi import ACTION, EXIT, EYE, HP, PLAYER, Game, enter_level, position, take_control
from repeat import inputs

LEVEL = "Forbidden Mansion"


@pytest.fixture
def g(request):
    """A level with the player standing in it; nothing is drawn."""
    with Game(request.node.name, pictures=False, timeout=30) as g:
        enter_level(g, LEVEL)
        take_control(g)
        yield g


def moved(g, ticks, held):
    a = position(g)
    g.step(ticks, held)
    b = position(g)
    return abs(b[0] - a[0]) + abs(b[2] - a[2])


def test_enters_the_level(g):
    s = g.state()
    assert (s["level"], s["live"], s["hp"]) == (LEVEL, True, s["hp_max"])


def test_moves(g):
    assert moved(g, 30, "") < 10
    assert moved(g, 30, "lup") > 3000


@pytest.mark.parametrize("button", ["b", "y"])
def test_attacks(g, button):
    assert g.u32(ACTION) == 0
    g.step(4, button)
    assert g.u32(ACTION) != 0
    g.run_until(lambda g: g.u32(ACTION) == 0, 150)


def test_pause_and_resume(g):
    g.step(4, "start")
    g.step(30)
    before = g.read(*PLAYER)
    assert moved(g, 60, "lup") == 0 and g.read(*PLAYER) == before
    g.step(4, "b")
    g.step(30)
    assert moved(g, 30, "lup") > 3000


def test_death_and_restart(g):
    g.write(HP, struct.pack("<f", 0))
    g.step(120)  # falls, fades to the menu, on Restart Stage
    g.step(4, "a")
    g.step(30)
    g.step(4, "a")  # Yes
    g.run_until(lambda g: g.f32(HP) > 0 and g.u32(EXIT) == 0xFFFFFFFF, 900)
    take_control(g)
    s = g.state()
    assert (s["level"], s["hp"]) == (LEVEL, s["hp_max"])


def test_plays_the_same_in_slow_motion_drawn_or_not():
    def play(name, speed=0, shots=0, **kw):
        with Game(name, timeout=30, **kw) as g:
            enter_level(g, LEVEL)
            g.hash(PLAYER, EYE)
            g.speed(speed)
            if shots:
                g.record(5, "lup", per_tick=shots)
                return g.step(85, "lup")
            g.step(5, "lup")
            return g.step(85, "lup")

    fast = play("same_blind", pictures=False)
    assert play("same_slow", speed=1 / 2) == fast
    assert play("same_shots", shots=4) == fast
