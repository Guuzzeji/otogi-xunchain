"""The animation checks themselves, on made-up pictures: a bar sliding over a dark ground."""
import struct
import animation


def film(tmp_path, places, per_tick=1):
    out = []
    for n, at in enumerate(places):
        w, h = 256, 64
        row = b"".join(b"\xff\xff\xff\xff" if at <= x < at + 64 else b"\x20\x20\x20\xff" for x in range(w))
        f = tmp_path / f"shot_{100 + n // per_tick}_{n % per_tick + 1}of{per_tick}.bmp"
        f.write_bytes(b"BM" + bytes(16) + struct.pack("<ii", w, h) + bytes(28) + row * h)
        out.append(f)
    return out


def test_frozen(tmp_path):
    assert animation.frozen(film(tmp_path, [0, 16, 32, 48])) == []
    assert animation.frozen(film(tmp_path, [0, 16, 16, 16, 32])) == [(101, 103)]


def test_uneven(tmp_path):
    assert animation.uneven(film(tmp_path, [0, 0, 16, 32, 48, 64], 2), 2) == []
    assert animation.uneven(film(tmp_path, [0, 0, 160, 32], 2), 2) == ["101.1"]


def test_changed(tmp_path, monkeypatch):
    monkeypatch.setattr(animation, "APPROVED", tmp_path / "approved")
    assert animation.changed(film(tmp_path, [0, 16, 32]), "a") == []  # the first run is the approved one
    assert animation.changed(film(tmp_path, [0, 16, 32]), "a") == []
    assert animation.changed(film(tmp_path, [0, 64, 32]), "a") == [101]
    monkeypatch.setenv("OTOGI_APPROVE", "1")
    assert animation.changed(film(tmp_path, [0, 64, 32]), "a") == []


def test_edges_and_steps(tmp_path):
    f, = film(tmp_path, [80])
    cols = animation.steps(f, 0, 64)
    assert cols.index(max(cols)) == 79
