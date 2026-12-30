# Mesa, system SDL3, EGL, GL ES and fontconfig on Linux

Area: libraries · Status: reference · Issues: #49 (headers on SteamOS)
Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
On Linux the game and launcher use the system's SDL3, EGL and GL ES (Mesa on most distros) instead of ANGLE and the
SDL mingw zip. fontconfig picks the UI fonts. SteamOS ships the libraries but no headers.

## Where
- Link: `build.zig` links `SDL3`, `EGL`, `GLESv2`, `m` for the game (around line 79) and `SDL3`, `GLESv2` for the
  launcher (around line 145).
- Headers: SDL3 from the SDL mingw zip, Khronos EGL and GL ES from ANGLE's zip (commit `2f4c27d`, "Build on Linux without
  dev packages; SteamOS needs nothing installed"; refs #49).
- fontconfig: `src/host.zig` `fcMatch` runs `fc-match`; `src/ui.zig` and `setup/main.zig` map `sans-serif`,
  `sans-serif:bold`, `monospace` and an icon charset.
- Package install lines: `README.md` "Linux" section (Ubuntu/Debian `libsdl3-dev libegl-dev libgles-dev fontconfig`;
  Fedora `SDL3-devel mesa-libEGL-devel mesa-libGLES-devel fontconfig`; Arch `sdl3 mesa fontconfig`).
- Files that use it: `build.zig`, `src/host.zig`, `src/gl_hle.zig`, `src/ui.zig`, `src/apu_sdl3.c`, `src/linux_stubs.c`,
  `setup/main.zig`, `setup/window_sdl.cpp`.
- Added: 28c6b46 ("Build and run the game natively on Linux"); launcher in ae837d8 ("Add the Linux launcher and release
  it beside the exe").

## Details
- Why: the original roadmap M8 "Decisions (user confirmed)": "a native port, not Proton". Game: "the system's SDL3, EGL and GL ES (Mesa)
  in place of ANGLE, audio on SDL3."
- SteamOS: "SteamOS has them already: install nothing" (README). Headers were missing and the launcher stopped with
  MissingLibraries until 2f4c27d (commit message).
- WSL2 (dev testing): Mesa falls back to llvmpipe (about 21 ms a frame, 30 game fps at 2x). `GALLIUM_DRIVER=d3d12` runs it
  on the GPU through WSL's D3D12 (`../linux/`). README: start the launcher with
  `GALLIUM_DRIVER=d3d12 ./otogi-xunchain-linux-x86_64`; `MESA_D3D12_DEFAULT_ADAPTER_NAME=<part of GPU name>` picks a GPU.
- Environment: the settings menu sets variables through `host.setEnv`; an empty value removes it (`../linux/`).
- Vulkan: `gfx = vulkan` asks Mesa for Zink, its GL on Vulkan, with a fallback to the GL driver (`../linux/vulkan-on-linux.md`).
- RmlUi does not fall back for a missing font family on Linux (see rmlui.md).
- Versions: README requires SDL 3.2 or newer.

## Open
- Tested in WSL2 and a SteamOS VM; a real Linux PC, a real Steam Deck and a pad on Linux are untested.
- Mesa's GL ES feature set: `GL_EXT_depth_clamp` and S3TC are noted as present (`../linux/`).
