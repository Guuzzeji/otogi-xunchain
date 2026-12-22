# xboxrecomp (vendored toolkit, git subtree)

Area: libraries · Status: reference · Issues: none
Stages: none (milestone M1, M2, M8) · Updated: 2026-12-21

## Summary
xboxrecomp is the static recompilation toolkit by sp00nznet: Python lifter (XBE parser, disassembler, function
id, ABI analysis, C translator) plus C runtime (kernel, APU, NV2A, D3D8, input, USB). It lives in `xboxrecomp/` as a
git subtree of upstream v0.16. Reuse it; do not rewrite or reformat it.

## Where
- Subtree: `xboxrecomp/`, upstream `https://github.com/sp00nznet/xboxrecomp` at v0.16.0 (the original roadmap M0 step 1:
  `git subtree add --prefix xboxrecomp ... v0.16.0 --squash`). Squash commit `da52cb2` ("Squashed 'xboxrecomp/'
  content from commit f0f8a46"), merged as `9e3a69e`, both 2026-11-01 per `git log -- xboxrecomp`.
- C runtime build: `build.zig` `toolkit_c`, `toolkit_windows`, `toolkit_posix` lists, with the include paths
  `xboxrecomp/include` and `xboxrecomp/src`.
- Lifter run: from `xboxrecomp/`, `../.venv/Scripts/python -m tools.<step>` (CLAUDE.md; see python-and-capstone.md).
- Boot template: `xboxrecomp/templates/new-game/src/main.c` (ported to `src/main.zig`).
- Files that use it: `build.zig`, `src/main.zig`, `src/manual.zig`, `src/gl_hle.zig`, `src/d3d.zig`, `src/input.zig`,
  `src/pad.zig`, `src/apu_sdl3.c`, `src/linux_stubs.c`, `src/recomp/gen/` (generated).

## Details
- Why: the original roadmap "Decisions": "xboxrecomp goes in as a `git subtree` of upstream **v0.16** at `xboxrecomp/`. Port
  Sneak King toolkit patches only when Otogi hits the same bug." README: "The toolkit does the hard part: parsing the
  XBE, lifting thousands of x86 functions to C, and standing in for the Xbox kernel, audio and controllers."
- Toolkit runs under `zig cc` with no patches (`../toolchain/`).
- Linux: the MMIO trap for x86-64 Linux (`platform/mmio_decode.h` with `mmio_ctx_t`), valid-handle checks in
  `win32_compat.c`, and case-insensitive file names went into the toolkit in commit `28c6b46` ("Build and run the game
  natively on Linux"). `win32_compat.c` is the only file in `toolkit_posix`.
- `input/xinput_device.c` is left out of the build on purpose: `src/input.zig` (SDL3) replaces it (`build.zig`).
- `nv2a_pb_replay.c` references another game's symbols (`g_suppress_present`, `g_fe_cursor`,
  `fe_menu_get_pb_state`); they are stubbed in `src/main.zig` (`../toolchain/`).
- Upstream license and contributors: `xboxrecomp/LICENSE`, `xboxrecomp/CONTRIBUTORS.md`. README credits Ned Heller
  (sp00nznet).

## Open
- Upstream toolkit fixes are not pulled in automatically; a subtree update is a manual step (not recorded).
- Lifter gaps (`/* mnemonic */` holes) were fixed in `xboxrecomp/tools/recomp/translator.py` for Sneak King
  (the original roadmap M2); whether any change has been made for Otogi is not recorded here.
