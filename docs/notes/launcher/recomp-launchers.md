# RecompLauncher, Quiver and recomp.board: recomplauncher.json, --prepare, --play

Area: launcher · Status: reference · Issues: #61
Stages: none · Updated: 2026-12-30

## Summary
Other launchers install, build, start and update Otogi through `recomplauncher.json` and two windowless modes of our launcher. `.recomp.json` only describes the project to recomp.board.

## Where
- `recomplauncher.json`: the copy asked for, setup, start, saves, folders, settings. RecompLauncher and Quiver both read
  it, from inside the release package only. Schema: https://recomplauncher.com/schema/recomplauncher.json, guide:
  `docs/DEVELOPERS.md` in elripalda/RecompLauncher.
- `.recomp.json`: read daily by recomp.fyi from the default branch. Schema: https://recomp.fyi/schema/v1.json. It must
  not mention a disc image or where to get one, or the board refuses it. Update `status` when it changes.
- `setup/main.zig` `prepare`, `playNow`; arguments in `setup/logic.zig` `cli`.
- `.github/pack.sh`: the `.zip`, `.tar.gz` and AppImage, each with `recomplauncher.json` inside.
- Env: `RECOMPLAUNCHER=1`, `RECOMPLAUNCHER_DATA=<folder>` (both launchers set them).

## Details
- `--prepare [--game=<image or folder>] --out <folder>`: the same `worker` as the window's build. It prints
  `progress <0..1> <step>` lines, then `setup.log`, then on failure the reason as the last line; exit code 0 or 1.
  A wrong disc is `wrong-input game <reason>`, which sends the player back to pick another.
- It runs again after every update. Stamp `version` in `build/.stamps` says whose build the other stamps are: another
  version's are dropped except `extract`, so an update needs no disc (`keeps_copy`). Stamp `prepared` is written last;
  with it, the same version and `otogi.exe`, the step says `Already built` at once. A stopped run resumes by stamp.
- `--game=` is one argument on purpose: launchers leave the whole argument out when the player's copy is gone.
- Linux: `--prepare` starts itself again as `--prepare-supervised` (`supervise`, `stopWithParent`). Quiver cancels with
  SIGKILL on the one process it started, which left the Python step running; now the kernel tells the second process
  (PR_SET_PDEATHSIG) and it kills the running tool's group. Windows has the job object.
- `--play <folder>`: starts the game and lives as long as it does (Linux: becomes it), with its exit code.
- Quiver opens our window first by default (`openOwnLauncher`): it starts `start` without `--play` and `RECOMPLAUNCHER`
  (`with_own_launcher`, `port_setup.rs`), so only the folder and `RECOMPLAUNCHER_DATA` are left. Its settings can turn that off.
- With `RECOMPLAUNCHER` set (or only `RECOMPLAUNCHER_DATA`: `hosted`) there is no self-update
  (`no_update`) and no copy of the launcher in the install folder (`installSelf`), so the pause menu has no "Quit to launcher". With `RECOMPLAUNCHER_DATA`, saves are in `<data>/saves`
  (`src/main.zig` and `saveDir`), and the window, opened without setup, uses `<data>/Otogi`.
  `saves` in the JSON names only `UDATA`: beside it are 4.9 GB of sparse `Partition*.img` files a backup would copy.
- Which release file a launcher takes is by name: a `.zip` with `windows` and `x64` beats the bare `.exe`, and an
  AppImage beats a tarball (`src-tauri/src/assets.rs` in RecompLauncher).
- AppImage: a pinned static runtime (type2-runtime 20251108) with a zstd squashfs after it. Launchers unpack it and
  start `AppRun` with no `APPIMAGE`. Opened by hand it runs from a read-only mount, so `main` takes the folder of the
  `.AppImage` file instead, and updates are left to the copy in the install folder.

## Open
- RecompLauncher's guide wants everything a build needs inside the release; ours downloads Zig, Python and packages.
- The game still links the system's SDL3, EGL and GL ES on Linux: the AppImage does not remove that need.
