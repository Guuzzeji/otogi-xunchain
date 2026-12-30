---
name: clean-up
description: Free the disk space that testing and building leave behind - old test runs in logs/e2e, test builds, build caches, finished worktrees, the copies in WSL - without touching the disc's files, saves or unfinished work. Use when the user asks to clean up or is short of disk space, and offer it after long testing sessions.
---

# Clean up after testing and building

Measure, say what would go and how big it is, then delete. Only step 1 may be done without asking.

**The trap: links to the disc's files.** Test runs and worktrees hold a `game` (and `.venv`) that is a junction to
the real folder. A recursive delete can go through it and empty the user's game. Remove the link itself first
(`os.unlink` in Python, `cmd /c rmdir <link>` without `/s`; Linux `rm <link>` without a slash at the end), check that
it is gone and that the real `game/default.xbe` is still there, then delete the folder.

1. **Old test runs** (`logs/e2e/<name>`: logs, pictures, fresh saves):
   `.venv/Scripts/python tests/e2e/clean.py`, then `--delete`; for another checkout add its `logs/e2e` folder. It takes runs over a day old (`--older 0`: all),
   handles the link, and leaves builds, reports and running games. Keep a run whose pictures an open report or
   issue points to: copy them out first.
2. **Ask first, with the size of each:**
   - Extra builds, `logs/e2e/build-*`. `logs/e2e/build` stays, or the next test builds from nothing.
   - `.zig-cache` of a checkout. Safe but the next build takes minutes, not seconds; not during a build.
   - WSL: `~/otogi-e2e*` (one a checkout; `run.py` makes it again) and other `~/otogi-*` copies. `~/otogi-run` may hold saves.
   - Other files in `logs/`: look at what they are.
3. **Worktrees** (`git worktree list`). Suggest one only if `git -C <it> status --short` is empty **and** its
   branch is merged (`git branch --merged main`) or on GitHub, and nobody works in it. List them and let the user
   pick. Then unlink its `game` and `.venv`, and `git worktree remove <it>`: never `--force`, never by deleting the
   folder. It also drops ignored files (`logs/`, `src/recomp/gen/`), so look there first. Leave the branch.
4. **Never:** `game/`, the ISO, `analysis/`, `src/recomp/gen/` of the main checkout, saves (`%LOCALAPPDATA%\Otogi`,
   `~/.local/share/Otogi`), `settings.ini`, git stashes, or processes you did not start. A game left running with no
   window: show the user its process id and ask.

End with the space won, and what was left and why.
