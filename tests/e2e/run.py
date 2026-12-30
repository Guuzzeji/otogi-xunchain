"""Build the game and run the scenarios, on Windows and in WSL at the same time.

    python tests/e2e/run.py [--only windows|linux] [pytest arguments]

Needs zig on PATH (in WSL: on PATH or unpacked in ~/zig) and pytest in this Python; WSL borrows it.
WSL builds a copy in ~/otogi-e2e-<name of this checkout's folder>, so two checkouts do not mix. The disc's files stay on this PC.
"""
import os, subprocess, sys, threading, time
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
python3 -m pytest -q -p no:cacheprovider tests/e2e "$@"
"""


def native(args):
    exe = OUT / "build" / "bin" / ("otogi.exe" if os.name == "nt" else "otogi")
    env = os.environ | {"OTOGI_EXE": str(exe)}
    build = subprocess.run(["zig", "build", "-p", str(OUT / "build")], cwd=ROOT, capture_output=True, text=True, errors="replace")
    if build.returncode:
        return build
    return subprocess.run([sys.executable, "-m", "pytest", "-q", "-p", "no:cacheprovider", "tests/e2e", *args], cwd=ROOT, env=env, capture_output=True, text=True, errors="replace")


def wsl(args):
    def path(p):  # C:/x -> /mnt/c/x
        return f"/mnt/{p.drive[0].lower()}{p.as_posix()[2:]}"
    files = subprocess.run(["git", "ls-files", "-co", "--exclude-standard"], cwd=ROOT, capture_output=True, text=True, check=True).stdout
    (OUT / "files.txt").write_text("".join(f + "\n" for f in files.splitlines() if (ROOT / f).is_file()), newline="\n")
    script = OUT / "wsl.sh"
    site = Path(__import__("pytest").__file__).parents[1]
    script.write_text(f"SRC='{path(ROOT)}' COPY=~/'otogi-e2e-{ROOT.name}' SITE='{path(site)}'\n{WSL}", newline="\n")
    return subprocess.run(["wsl.exe", "-e", "bash", path(script), *args], capture_output=True, text=True, errors="replace")


def main():
    args, only = sys.argv[1:], None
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
