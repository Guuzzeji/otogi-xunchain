# How the codebase works

A map for finding things: what each part owns, how a frame and a build flow through them, and where to look.
The details are in the notes folders (`docs/README.md`). Keep this file current: the `notes` skill
(`.claude/skills/notes/SKILL.md`) checks it after every change that adds, moves or removes a file.

## The pieces

```
default.xbe ──xboxrecomp (Python lifter)──> src/recomp/gen/*.c  (~6,200 guest functions as C)
                                               │
xboxrecomp/src (C runtime: kernel, APU, USB) ──┤
src/*.zig, src/*.c, src/ui.cpp (host) ─────────┴─ zig build ──> otogi.exe / otogi
setup/ (launcher) ──zig build setup──> otogi-xunchain.exe: runs the lift and that build on the player's PC
```

## Top level
- `build.zig`, `build.zig.zon`: one build for the game, the launcher, tests and two tools (`zig build unpack`,
  `zig build pe`). The zon pins ANGLE, SDL3, RmlUi and FreeType. The version lives in the zon.
- `xboxrecomp/`: the vendored toolkit (git subtree). Python lifter in `tools/`, C runtime in `src/`
  (kernel, APU audio, USB pads, NV2A helpers). Reuse it; don't rewrite or reformat it.
- `seeds/manual.h`: which guest functions the host replaces or wraps; the lifter reads it (`--exclude-manual`).
- `settings.ini`: the template the launcher installs, one comment block per setting.
- `recomplauncher.json`, `.recomp.json`: how RecompLauncher and Quiver set the game up, and the recomp.board entry (`launcher/recomp-launchers.md`).
- `src/`: the game's host. `setup/`: the launcher. `docs/`: these notes and the screenshots.
- `tests/e2e/`: Python scripts that play the game through the harness (local only: they need the disc's files);
  `perf.py` there measures and maps what frames cost (`docs/notes/toolchain/performance-tests.md`).
  `run.py` builds and runs the scenarios on Windows and in WSL; `mcp_server.py` lets an agent play (`.mcp.json`).
- `.github/`: CI and the nightly pre-release (`ci.yml`), the PR check (`pr.yml`), the release (`release.yml`), `check-baseline.sh`, the packages (`pack.sh`: zip, tarball, AppImage).
- `.claude/skills/`: `clean-up`, `game-testing`, `notes`, `pr`, `readme`, `ux-review`, `vm-testing`. `.claude/agents/`: `game-tester`
  (plays), `otogi-explore` (answers how things work now).

## The game (`src/`)
- `main.zig`: boot. Reads `settings.ini` into `RECOMP_*` env vars (`loadSettings`), maps the XBE, starts the
  toolkit's kernel, runs the lifted entry point. Crash handler on Linux.
- `manual.zig`: hand-written overrides of guest functions (`export fn sub_XXXXXXXX`) and hooks the lifted code
  calls: boot fixes, XInput HLE, widescreen projection, camera speed.
- `d3d.zig`: the guest side of the D3D8 HLE: guest memory, XDK 5455 addresses and enums, vertex formats, texture
  formats, the NV2A vertex program translator, the dirty-state rules for recorded pushbuffers.
- `gl_hle.zig` (largest file): the game's D3D8 replayed on GL ES 3 (ANGLE on Windows, Mesa on Linux). Setters
  mirror state; `draw`, Clear, CopyRects and Swap are recorded; the render thread draws them. Also: 2D edge rules
  (`extend2d` for widescreen, `bottom2d`), frame interpolation (`frameMatch`, `frameReplay`), mesh cache, shader
  cache and list (`warm`).
- `pacer.zig`: the running cost of one in-between frame, which decides how many are drawn; the arithmetic of other
  tick rates.
- `logic_rate.zig`: `logic_fps`: the game's step at 60 or 72 and the hooks that correct what ignores it.
- `input.zig`, `pad.zig`: SDL3 pads, keyboard and mouse into the guest pad; Back+Start opens the pause menu.
- `harness.zig`: test runs stepped by a script over a local socket (`RECOMP_HARNESS`), on a clock that follows the
  ticks; `docs/notes/toolchain/test-harness.md`.
- `host.zig`: the few OS calls std lacks (lock, clock, sleep, env), Win32 or libc.
- `ui.zig`, `ui.cpp`: the RmlUi host for in-game menus. `settings_menu.zig` (pause menu, `src/ui/settings.rml`),
  `debug_menu.zig` and `cheats.zig` (F1, `src/ui/debug.rml`), the metrics overlay.
- `shaders.bin`: the list of GL programs built at start-up (recorded with `RECOMP_SHADER_RECORD=1`).
- `apu_sdl3.c`, `linux_stubs.c`: Linux-only audio out and stubs. `xiso.zig`, `xbe_to_pe.zig`: dev tools.

## The launcher (`setup/`)
- `main.zig`: pages (Play, Install, Settings, Saves, What's new, Help), the build pipeline, downloads,
  self-update, version switching.
- `logic.zig`: what needs no window: `settings.ini` as a form (shared with the pause menu), release notes as
  markup, version order, the dump check, the icon map. `zig build test` covers it.
- `window.cpp` (Win32 + D3D11) and `window_sdl.cpp` (SDL3 + GL ES, Linux and SteamOS): twin RmlUi hosts with the
  same C functions. `ui_common.h`: what they share with the game's `ui.cpp`.
- `ui/launcher.rml`, `ui/theme.rcss`: the markup and the theme (the game's menus use the theme too).
- `assets/`: art, fonts, icons, third-party notices. `png.zig`: PNG decoding for Linux.

## A frame
1. Game thread: the lifted code runs the game logic once per 30 Hz frame (`logic_fps` makes it 60 or 72 in levels)
   and calls D3D8.
2. Wrapped D3D setters run the lifted setter, then `gl_hle` mirrors the state. Draws and clears are recorded
   into a frame, not drawn (the game thread calls no GL).
3. Swap hands the frame to the render thread and waits until the frame before is shown: the 30 Hz pacing.
4. Render thread (`renderThread`): draws in-between frames blended from the last two game frames (when
   `framerate` > 30), then the frame itself, then the menus and overlay (`blitWindow`, RmlUi), then presents.
   It also pumps SDL events and polls the pads (`input.poll`); the game thread reads the last pad state.
   While the pause menu or the F1 menu's Pause holds the frame (`debug_menu.holdFrame`), it shows that frame again
   and holds the sound chip with it (`mcpx_apu_host_pause`).
5. Read-backs (a game lock of a GPU-only surface) make the game thread wait while the render thread draws what
   is recorded so far (`serveSync`).

## A build (on the player's PC, by the launcher)
1. Check the disc (`logic.checkXbe`), extract `game\`, unpack the embedded source into `build\`.
2. `zig build --fetch` (ANGLE, SDL3, RmlUi, FreeType), then Python and Capstone. Each step is stamped in
   `build\.stamps`, so a stopped build resumes.
3. Lift: `xbe_parser`, `disasm`, `func_id`, `abi_analysis`, `recomp --exclude-manual seeds/manual.h`.
4. `zig build` into the install folder; copy `settings.ini` unless the player has one; copy the launcher there.

## Settings
`settings.ini` → `main.zig loadSettings` sets `RECOMP_<KEY>` unless the environment already has it → each
module reads its variable. The launcher's Settings page and the pause menu edit the file through
`setup/logic.zig`; settings marked `.live` re-apply at once (render thread), the rest after a restart.

## Where to look
- A guest address or `sub_XXXXXXXX`: grep `src/` and `docs/notes/`; the lifted body is in `src/recomp/gen/`.
- Something drawn wrong: `docs/notes/game-runtime/` (past fixes), `docs/notes/renderer/`; `logs\drawlog`.
- Input and the camera: `docs/notes/core-game/`, `src/input.zig`, `src/pad.zig`, `src/manual.zig`.
- Menus: `docs/notes/ui/`. Launcher: `docs/notes/launcher/`. Linux: `docs/notes/linux/`.
- Lifting and releases: `docs/notes/toolchain/`. Dependencies and why: `docs/notes/libraries/`.
