"""Build the game and run the scenarios, on Windows and in WSL at the same time.

    python tests/e2e/run.py [--only windows|linux] [pytest arguments]

Needs zig on PATH (in WSL: on PATH or unpacked in ~/zig) and pytest in this Python; WSL borrows it.
WSL builds a copy in ~/otogi-e2e-<name of this checkout's folder>, so two checkouts do not mix. The disc's files stay on this PC.
"""
import os, subprocess, sys, threading, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "logs" / "e2e"

WSL = r"""
set -e
cd "$SRC"; mkdir -p "$COPY"
tar cf - -T logs/e2e/files.txt src/recomp/gen | tar xf - -C "$COPY"
cd "$COPY"
[ -e game ] || ln -s "$SRC/game" game
[ -d .git ] || { git init -q . && git -c user.name=e2e -c user.email=e2e@localhost commit -q --allow-empty -m e2e; }
export PATH="$PATH:$(dirname "$(ls ~/zig/zig ~/zig/*/zig 2>/dev/null | head -1)")" GALLIUM_DRIVER=d3d12 OTOGI_EXE="$PWD/logs/e2e/build/bin/otogi" PYTHONPATH="$SITE" PYTHONDONTWRITEBYTECODE=1
zig build -p logs/e2e/build
python3 tests/e2e/run.py --tests "$@"
"""


def native(args):
    exe = OUT / "build" / "bin" / ("otogi.exe" if os.name == "nt" else "otogi")
    env = os.environ | {"OTOGI_EXE": str(exe)}
    build = subprocess.run(["zig", "build", "-p", str(OUT / "build")], cwd=ROOT, capture_output=True, text=True, errors="replace")
    if build.returncode:
        return build
    return subprocess.run([sys.executable, __file__, "--tests", *args], cwd=ROOT, env=env, capture_output=True, text=True, errors="replace")


def tests(args):
    """Every test on its own pytest, a few at a time: each has a game and a folder of its own."""
    pytest = [sys.executable, "-m", "pytest", "-q", "-p", "no:cacheprovider"]
    found = subprocess.run([*pytest, "--collect-only", "tests/e2e", *args], cwd=ROOT, capture_output=True, text=True, errors="replace").stdout
    ids = [line for line in found.splitlines() if "::" in line]
    if not ids:
        print(found)
        return 1

    def one(test):
        t0 = time.monotonic()
        r = subprocess.run([*pytest, "--tb=short", test], cwd=ROOT, capture_output=True, text=True, errors="replace")
        return test, r.returncode, (r.stdout + r.stderr).strip(), time.monotonic() - t0

    # ponytail: 6 games at once suits 8 cores and up; fewer on a smaller PC
    with ThreadPoolExecutor(min(6, max(1, (os.cpu_count() or 2) // 2))) as ex:
        done = list(ex.map(one, ids))
    for test, code, text, _ in done:
        if code:
            print(f"---- {test}\n{text}")
    skipped = sum(" skipped" in text for _, code, text, _ in done if not code)
    known = sum(" xfailed" in text for _, code, text, _ in done if not code)
    bad = [test for test, code, *_ in done if code]
    print("slowest: " + ", ".join(f"{t.split('::')[1]} {s:.0f} s" for t, _, _, s in sorted(done, key=lambda d: -d[3])[:3]))
    print(f"{len(done) - len(bad) - skipped - known} passed, {known} known bugs, {skipped} skipped, {len(bad)} failed {' '.join(bad)}")
    return bool(bad)


def wsl(args):
    def path(p):  # C:/x -> /mnt/c/x
        return f"/mnt/{p.drive[0].lower()}{p.as_posix()[2:]}"
    files = subprocess.run(["git", "ls-files", "-co", "--exclude-standard"], cwd=ROOT, capture_output=True, text=True, check=True).stdout
    (OUT / "files.txt").write_text("".join(f + "\n" for f in files.splitlines() if (ROOT / f).is_file()), newline="\n")
    script = OUT / "wsl.sh"
    site = Path(__import__("pytest").__file__).parents[1]
    # The card with the most memory: WSL takes the first, and an Intel UHD 770 there draws all black.
    gpu = os.environ.get("MESA_D3D12_DEFAULT_ADAPTER_NAME") or subprocess.run(
        ["powershell", "-NoProfile", "-Command", "(Get-CimInstance Win32_VideoController | Sort-Object AdapterRAM | Select-Object -Last 1).Name"],
        capture_output=True, text=True).stdout.strip()
    script.write_text(f"SRC='{path(ROOT)}' COPY=~/'otogi-e2e-{ROOT.name}' SITE='{path(site)}'\nexport MESA_D3D12_DEFAULT_ADAPTER_NAME='{gpu}' OTOGI_APPROVE='{os.environ.get("OTOGI_APPROVE", "")}'\n{WSL}", newline="\n")
    return subprocess.run(["wsl.exe", "-e", "bash", path(script), *args], capture_output=True, text=True, errors="replace")


def main():
    args, only = sys.argv[1:], None
    if args[:1] == ["--tests"]:
        return tests(args[1:])
    if args[:1] == ["--only"]:
        only, args = args[1], args[2:]
    OUT.mkdir(parents=True, exist_ok=True)
    here = "windows" if os.name == "nt" else "linux"
    jobs = {here: native} | ({"linux": wsl} if here == "windows" else {})
    done, t0 = {}, time.monotonic()

    def run(name):
        r = jobs[name](args)
        done[name] = r.returncode
        text = (r.stdout + r.stderr).strip()
        (OUT / f"{name}.txt").write_text(text, encoding="utf-8")
        print(f"== {name}, {time.monotonic() - t0:.0f} s\n" + "\n".join(line[:200] for line in text.splitlines()[-25:]), flush=True)

    threads = [threading.Thread(target=run, args=(n,)) for n in jobs if only in (None, n)]
    [t.start() for t in threads]
    [t.join() for t in threads]
    print("  ".join(f"{n}: {'pass' if r == 0 else 'FAIL'}" for n, r in done.items()))
    return any(done.values()) or not done


if __name__ == "__main__":
    sys.exit(main())
