"""clean.py must never reach the disc's files through a run's link to them."""
import os, subprocess, sys, time
import clean
from otogi import WINDOWS


def link(at, to):
    if WINDOWS:
        import _winapi
        _winapi.CreateJunction(str(to), str(at))
    else:
        at.symlink_to(to)


def test_clean(tmp_path):
    disc = tmp_path / "game"
    disc.mkdir()
    (disc / "default.xbe").write_text("precious")
    e2e = tmp_path / "e2e"
    for name in ("old", "new", "busy", "build"):
        (e2e / name).mkdir(parents=True)
        (e2e / name / "otogi.log").write_text("x" * 1000)
        if name != "new":
            os.utime(e2e / name / "otogi.log", (time.time() - 90000,) * 2)
        if name != "build":  # not a run
            link(e2e / name / "game", disc)
    busy = subprocess.Popen([sys.executable, "-c", "input()"], cwd=e2e / "busy", stdin=subprocess.PIPE)
    try:
        time.sleep(0.5)
        left = lambda: sorted(d.name for d in e2e.iterdir())
        clean.main([str(e2e)])
        assert left() == ["build", "busy", "new", "old"]
        clean.main(["--delete", str(e2e)])
        assert left() == ["build", "busy", "new"]
    finally:
        busy.communicate(b"\n")
    clean.main(["--delete", "--older", "0", str(e2e)])
    assert left() == ["build"]
    assert (disc / "default.xbe").read_text() == "precious"
