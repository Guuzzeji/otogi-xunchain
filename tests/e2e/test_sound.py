"""Sound that stops or turns to noise (issues #59 and #41)."""
import math, random, struct, wave
from array import array
import sound
from otogi import Game, enter_level, take_control


def recording(tmp_path, *parts):
    """A WAV of a second of each part: a function of the sample's number."""
    path = tmp_path / "made.wav"
    with wave.open(str(path), "wb") as w:
        w.setparams((2, 2, sound.RATE, 0, "NONE", ""))
        for f in parts:
            w.writeframes(array("h", (v for n in range(sound.RATE) for v in [int(f(n))] * 2)).tobytes())
    return sound.heard(path)


def test_the_checks_themselves(tmp_path):
    r = random.Random(1)
    tone = lambda n: 5000 * math.sin(n * 0.05)
    noise = lambda n: r.uniform(-9000, 9000)
    quiet = lambda n: 0
    assert sound.faults(recording(tmp_path, tone, quiet, tone)) == []  # a pause is not a fault
    assert sound.faults(recording(tmp_path, tone, noise, tone)) == ["noise at second 1"]
    assert sound.faults(recording(tmp_path, tone, quiet, quiet, quiet)) == ["silent from second 1 to 4"]


def played(name, hold_music=False, **kw):
    """20 s in a level -> (pieces of music read a second, what was heard)."""
    with Game(name, wav=True, timeout=30, **kw) as g:
        g.speed(0)
        enter_level(g, "Forbidden Mansion")
        take_control(g)
        if hold_music:
            g.held = {at + 0x1E8: struct.pack("<I", 3) for at in sound.STREAMS}
        if kw.get("real"):
            g.speed(1)
        before, pieces = sound.recorded(g), sound.music(g)
        g.step(600)
        pieces = sound.music(g) - pieces
        after = sound.recorded(g)
    return pieces / 20, sound.heard(g.dir / "audio.wav", before)[:int(after - before)]


def test_music_plays_on():
    """As a player has it: the threads side by side, the sound card at its own pace."""
    pieces, heard = played("music", real=True)
    assert pieces > 2 and not sound.faults(heard), (pieces, heard)


def test_stalled_music_is_noticed():
    """With the level's streams held, as the check above must see it."""
    pieces, heard = played("music_held", hold_music=True, pictures=False)
    assert pieces < 1.5 and sound.faults(heard), (pieces, heard)
