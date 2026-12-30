"""Is the sound right? From a run's recording, or any RECOMP_AUDIO_WAV file.

    python tests/e2e/sound.py logs/e2e/mine/audio.wav [from second]

    heard(path)       [(loudness, roughness)] of each second: the mean level (0 to 32767), and how often
                      the wave changes sign (0 to 1; music and voices under 0.2, noise about 0.5)
    faults(heard)     what is wrong with it, in words: silence, noise (issue #59)
    recorded(g)       how many seconds a running game has recorded
    music(g)          how many pieces of the level's music the game has read from the disc: some 3 a second
"""
import math, re, sys, wave
from array import array
from operator import mul

RATE = 48000
STREAMS = 0x1318944, 0x1318BAC  # the two music streams; +0x1E8: 2 plays, 3 is held. Never ask one to stop (+0x1EC = 3) from outside: the game waits for it for ever
SILENT, LOUD, ROUGH = 30, 300, 0.35


def heard(path, start=0):
    out = []
    with wave.open(str(path)) as w:
        w.setpos(min(int(start * RATE), w.getnframes()))
        while len(data := w.readframes(RATE)) == RATE * 4:
            left = array("h", data)[::2]
            signs = [v > 0 for v in left]
            out.append((math.sqrt(sum(map(mul, left, left)) / RATE), sum(map(bool.__ne__, signs, signs[1:])) / RATE))
    return out


def recorded(g):
    return (g.dir / "audio.wav").stat().st_size / 4 / RATE


def faults(seconds, quiet=3):
    """`quiet` seconds in a row of silence and more, and every second of noise."""
    out, since = [], None
    for t, (loud, rough) in enumerate(seconds + [(LOUD, 0)]):
        if loud < SILENT:
            since = t if since is None else since
            continue
        if since is not None and t - since >= quiet:
            out.append(f"silent from second {since} to {t}")
        since = None
        if loud > LOUD and rough > ROUGH:
            out.append(f"noise at second {t}")
    return out


def music(g):
    return len(re.findall(r"\[READ\] from=0x000E1BDC .* want=73728 got=73728", (g.dir / "otogi.log").read_text(errors="replace")))


if __name__ == "__main__":
    seconds = heard(sys.argv[1], float((sys.argv[2:] or [0])[0]))
    for t, (loud, rough) in enumerate(seconds):
        print(f"{t:4} s  {loud:6.0f}  {rough:.3f}")
    print("\n".join(faults(seconds)) or "no silence, no noise")
