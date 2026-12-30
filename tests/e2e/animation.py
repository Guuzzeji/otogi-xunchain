"""Is an animation right? From Game.record()'s pictures, in a fraction of their size.

    frozen(shots)            ticks where nothing moved for a while
    uneven(shots)            blended pictures that are not between their two ticks
    changed(shots, name)     ticks that differ from the approved run of that name

Approved runs stay on this PC (logs/e2e/approved): they are the game's pictures, and another graphics
card draws slightly others. The first run is taken as approved; OTOGI_APPROVE=1 takes a new one.
"""
import json, os, re, struct, zlib
from base64 import b64decode, b64encode
from otogi import ROOT, strip

APPROVED = ROOT / "logs" / "e2e" / "approved"


def thumb(f, step=16):
    """Every 16th pixel each way, all three colours."""
    d = f.read_bytes()
    w, h = struct.unpack_from("<ii", d, 18)
    out = bytearray()
    for y in range(step // 2, h, step):
        row = d[54 + y * w * 4:][:w * 4]
        for c in range(3):
            out += row[c + step * 2::step * 4]
    return bytes(out)


def apart(a, b):
    """0 the same, 255 black against white."""
    return sum(abs(x - y) for x, y in zip(a, b)) / len(a)


def label(f):
    tick, i, n = re.findall(r"\d+", f.name)
    return int(tick) if i == n else f"{tick}.{i}"


def frozen(shots, ticks=3):
    """Where `ticks` pictures in a row and more are the same, to the last pixel."""
    out, start = [], 0
    whole = [zlib.crc32(f.read_bytes()) for f in shots]
    for i in range(1, len(shots) + 1):
        if i == len(shots) or whole[i] != whole[start]:
            if i - start >= ticks:
                out.append((label(shots[start]), label(shots[i - 1])))
            start = i
    return out


def uneven(shots, per_tick, slack=1.5):
    """Pictures blended between two ticks lie between them: each is no further from either than
    these are from each other (`slack` more, for what cannot be blended and shows in one)."""
    t = [thumb(f) for f in shots]
    out = []
    for k in range(per_tick - 1, len(t) - per_tick, per_tick):
        whole = apart(t[k], t[k + per_tick])
        for i in range(k + 1, k + per_tick):
            if max(apart(t[k], t[i]), apart(t[i], t[k + per_tick])) > whole * 1.1 + slack:
                out.append(label(shots[i]))
    return out


def changed(shots, name, slack=1.0):
    """[] if it looks as approved. Else the pictures that do not; both runs as strips in APPROVED."""
    APPROVED.mkdir(parents=True, exist_ok=True)
    path = APPROVED / f"{re.sub(r'[^A-Za-z0-9]+', '-', name)}.json"
    now = [thumb(f) for f in shots]
    if not path.exists() or os.environ.get("OTOGI_APPROVE") == "1":
        path.write_text(json.dumps([b64encode(zlib.compress(t)).decode() for t in now]))
        strip(shots, path.with_suffix(".png"), cols=10, shrink=4)
        return []
    then = [zlib.decompress(b64decode(t)) for t in json.loads(path.read_text())]
    out = [label(f) for f, a, b in zip(shots, now, then) if len(a) != len(b) or apart(a, b) > slack]
    if len(now) != len(then):
        out.append(f"{len(now)} pictures, {len(then)} approved")
    if out:
        strip(shots, path.with_suffix(".now.png"), cols=10, shrink=4)
    return out


def edges(f):
    """(first, last) column that is not black, and the width: where the picture ends at the sides."""
    d = f.read_bytes()
    w, h = struct.unpack_from("<ii", d, 18)
    lit = [x for x in range(w) if any(d[54 + (y * w + x) * 4 + 1] > 8 for y in range(20, h - 20, 8))]
    return (lit[0], lit[-1], w) if lit else (0, 0, w)


def steps(f, top, bottom):
    """How hard the picture changes from each column to the next, between two rows: a cut edge stands out."""
    d = f.read_bytes()
    w, h = struct.unpack_from("<ii", d, 18)
    rows = [d[54 + (h - 1 - y) * w * 4:][:w * 4] for y in range(top, bottom, 2)]
    return [sum(abs(r[x * 4 + 1] - r[x * 4 - 3]) for r in rows) / len(rows) for x in range(1, w)]
