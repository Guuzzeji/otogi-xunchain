"""Pause, our menu, a settings change, another window, a slow moment, again and again: the frame rate and the
sound must come back every time. On the PC's clock, as a player has it."""
import time
import pytest
import sound
from menus import KEYS, click, key, ours, screen
from otogi import Game, enter_level, position, take_control

TIMES = 4


@pytest.fixture
def g(request):
    with Game(request.node.name, real=True, wav=True, timeout=30, env={"RECOMP_FRAMERATE": "60"}) as g:
        g.speed(0)
        enter_level(g, "Forbidden Mansion")
        take_control(g)
        g.speed(1)
        g.step(30)
        yield g


def well(g, after):
    """Two seconds of play: 60 pictures a second again, music and no noise."""
    g.step(20)
    shown, pieces, at = g.metrics()["shown"], sound.music(g), sound.recorded(g)
    g.step(60)
    shown = (g.metrics()["shown"] - shown) / 60
    assert shown > 1.7, f"{shown:.2f} pictures a tick after {after}, not 2"
    assert sound.music(g) > pieces, f"no music after {after}"
    heard = sound.heard(g.dir / "audio.wav", at)
    assert not sound.faults(heard, quiet=1), f"after {after}: {heard}"


def walks(g):
    a = position(g)
    g.step(20, "lup")
    b = position(g)
    return abs(b[0] - a[0]) + abs(b[2] - a[2]) > 1000


def test_after_one_slow_picture(g):
    """Issues #15 and #1: one slow moment, such as a shader compiling, and the game stayed at 30 for good."""
    well(g, "nothing")
    for n in range(TIMES):
        g.slow_pass(300)
        well(g, f"slow picture {n + 1}")


def test_after_the_games_own_pause(g):
    for n in range(TIMES):
        g.step(4, "start")
        g.step(20)
        assert not walks(g)
        g.step(4, "b")
        well(g, f"pause {n + 1}")
    assert walks(g)


def test_after_our_menu_and_a_changed_setting(g):
    """F10 holds the game and its sound; a new resolution makes everything the picture is drawn in anew."""
    for n in range(TIMES):
        key(g, "f10")
        g.held_frame()
        click(g, "Settings")
        click(g, f"opt-scale-{1 + n % 2}")
        time.sleep(0.2)  # what the sound chip had begun
        at = sound.recorded(g)
        time.sleep(1)
        assert sound.recorded(g) - at < 0.1, "the sound plays on while F10 holds the game"
        key(g, "esc")
        key(g, "esc")
        assert not ours(g)
        well(g, f"F10 {n + 1}")
    assert walks(g)


def test_after_another_window(g):
    """The key held when the player looked away does not stay down, and works again after."""
    for n in range(TIMES):
        g.key(KEYS["w"], True)
        a = position(g)
        g.step(20)
        assert position(g) != a, "W does not walk"
        g.focus(False)  # W goes up elsewhere
        g.step(30)
        a = position(g)
        g.step(20)
        assert position(g) == a, "still walking with the window in the background"
        g.focus(True)
        well(g, f"another window {n + 1}")
