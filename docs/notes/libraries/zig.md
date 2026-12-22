# Zig 0.17.0 and zig cc (build system and host language)

Area: libraries · Status: reference · Issues: none
Stages: none (milestone M0, M6, M8) · Updated: 2026-12-21

## Summary
Zig 0.17.0 is the build system (`build.zig`), the host language (`src/*.zig`, `setup/*.zig`) and the C/C++ compiler
(`zig cc`, `zig c++`) for the toolkit's C, the lifted game C, RmlUi and FreeType. No Visual Studio is needed.

## Where
- Version pin: `build.zig.zon` `.minimum_zig_version = "0.17.0"` (since e74a418, M0).
- Setup download, Windows: `https://ziglang.org/download/0.17.0/zig-x86_64-windows-0.17.0.zip`, SHA-256
  `b5663f69581dcf391293fbf16c06cb80d81d806545ce618b4d0bab7f0eb8c428` (`setup/main.zig` `zig_dl`).
- Setup download, Linux: `https://ziglang.org/download/0.17.0/zig-x86_64-linux-0.17.0.tar.xz`, SHA-256
  `1cbe9df9f27e6b78d14ccbca43b6703a404ef79ef1c463de901d7f088d4e2026` (`setup/main.zig` `zig_dl`).
- Build: `build.zig` (the game `otogi`, launcher `otogi-xunchain`, `zig build test`, `zig build unpack`, `zig build pe`).
- Host code: `src/main.zig`, `src/gl_hle.zig`, `src/manual.zig`, `src/xiso.zig`, `setup/main.zig`.
- Files that use it: `build.zig`, `build.zig.zon`, `src/*.zig`, `setup/*.zig`, `src/host.zig`.

## Details
- Why: the original roadmap "Decisions" lists Zig for the build ("`zig cc` compiles the toolkit C and the lifted C, so no VS
  install is needed"), the host `main`, the manual overrides, the ANGLE renderer HLE, the ISO extractor and the setup GUI.
- Toolkit C under `zig cc`: "All 61 Windows toolkit C files build under `zig cc` (`x86_64-windows-gnu`) with no
  toolkit patches" (`../toolchain/`).
- The setup tool sets `ZIG_GLOBAL_CACHE_DIR` to `<out>\build\zig-cache` so Zig's cache, packages included, stays in
  the build folder (`setup/main.zig`).
- Zig is not on PATH in the dev shell (CLAUDE.md): prepend the WinGet package folder
  `zig.zig_Microsoft.Winget.Source_8wekyb3d8bbwe/zig-x86_64-windows-0.17.0`.
- Zig caches the configure step. After `src/recomp/gen` appears, a `zig build` that configured without it keeps the
  old result (`../launcher/`).
- `build.zig` sets `sanitize_c = .off`: Zig Debug enables UBSan for C, and its alignment check fires on 4-byte-aligned
  guest structs (`../core-game/sanitize-c-off.md`).
- `zig build` defaults to `-Doptimize=fast`: the Debug renderer could not keep up (`../renderer/d3d-to-gl-overview.md`).
- Why not later versions: not recorded.

## Open
- the original roadmap "Known risks" asked whether `zig cc` could build the toolkit (decided in M0: it can).
- Zig translate-c may fail on `recomp_types.h` macros (`MEM`, `ICALL`); the original roadmap suggests a C shim. Not recorded as
  having happened.
