"""Delete old test runs from logs/e2e. Lists them; --delete does it.

    python tests/e2e/clean.py [--older HOURS] [--delete] [another checkout's logs/e2e]

A run is a folder Game() made: a link `game` to the disc's files, and otogi.log. The link goes
first, by itself, so nothing can reach through it. Builds, reports and runs still going stay.
"""
import argparse, ctypes, os, shutil, sys, time
from pathlib import Path
from otogi import ROOT, WINDOWS


def is_link(p):
    return p.is_symlink() or p.is_junction()


def runs(folder):
    return [d for d in sorted(folder.iterdir()) if d.is_dir() and not is_link(d) and is_link(d / "game") and (d / "otogi.log").exists()]


def used(path):
    """Bytes on disk. A run's Partition*.img say 5 GB and are nearly empty (sparse)."""
    if not WINDOWS:
        return os.lstat(path).st_blocks * 512
    high = ctypes.c_ulong(0)
    low = ctypes.windll.kernel32.GetCompressedFileSizeW(ctypes.c_wchar_p(path), ctypes.byref(high))
    return os.lstat(path).st_size if low in (-1, 0xFFFFFFFF) else (high.value << 32) + (low & 0xFFFFFFFF)


def size(d):
    """Without what the links in it lead to."""
    total = 0
    for top, dirs, files in os.walk(d):
        dirs[:] = [x for x in dirs if not is_link(Path(top, x))]
        total += sum(used(os.path.join(top, f)) for f in files)
    return total


def in_use(d):
    if WINDOWS:  # a folder that is some program's working directory cannot be renamed
        there = d.with_name(d.name + ".cleaning")
        try:
            d.rename(there)
        except OSError:
            return True
        there.rename(d)
        return False
    for p in Path("/proc").glob("[0-9]*/cwd"):
        try:
            if p.resolve() == d.resolve():
                return True
        except OSError:
            pass
    return False


def delete(d):
    link = d / "game"
    os.unlink(link)  # the link itself, never what it leads to
    if os.path.lexists(link):
        raise OSError(f"{link} is still there")
    shutil.rmtree(d)


def main(argv=None):
    p = argparse.ArgumentParser()
    p.add_argument("--older", type=float, default=24, help="hours since the run last wrote its log (24)")
    p.add_argument("--delete", action="store_true")
    p.add_argument("folder", type=Path, nargs="?", default=ROOT / "logs" / "e2e")
    a = p.parse_args(argv)
    total = 0
    for d in runs(a.folder) if a.folder.is_dir() else []:
        age = (time.time() - (d / "otogi.log").stat().st_mtime) / 3600
        if age < a.older:
            continue
        n = size(d)
        if in_use(d):
            print(f"in use    {d.name}")
            continue
        if a.delete:
            delete(d)
        total += n
        print(f"{n / 1e6:6.0f} MB {age:6.0f} h  {d.name}")
    print(f"{total / 1e6:.0f} MB {'deleted' if a.delete else 'could go: add --delete'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
