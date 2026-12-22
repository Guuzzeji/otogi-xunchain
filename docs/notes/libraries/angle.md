# ANGLE (OpenGL ES 3 / EGL on Direct3D, Windows)

Area: libraries · Status: reference · Issues: none
Stages: none (milestone M3, M8) · Updated: 2026-12-21

## Summary
ANGLE provides EGL and OpenGL ES 3 on Windows, over Direct3D 11 (or Vulkan or OpenGL). The game's D3D8 calls are
redrawn through GL ES 3 on it. Windows only; Linux uses the system's EGL and GL ES (Mesa), see mesa-and-system-libs-linux.md.

## Where
- Pin: `build.zig.zon` `.angle`: `https://github.com/Guuzzeji/sneaky-whopper-recomp/releases/download/angle-feebf60/angle-feebf60-win-x64.zip`,
  `.lazy = true`. Zip SHA-256 `ca896706...c5d7` (comment in the zon; `../toolchain/`). Commit `feebf60` of Sneak King's build.
- Build: `build.zig` (around line 58) `b.lazyDependency("angle", .{})`; imports `lib/libEGL.dll.lib` and
  `lib/libGLESv2.dll.lib`; installs `bin/libEGL.dll`, `bin/libGLESv2.dll`, `bin/d3dcompiler_47.dll`, `bin/vulkan-1.dll`
  beside the exe.
- Headers: `angle.path("include")` is added for `src/gl.h` and the RmlUi/UI files on every OS.
- Added in 1c6f279 ("M3: render the title, menus and stage 1 through ANGLE").
- Files that use it: `build.zig`, `build.zig.zon`, `src/gl_hle.zig` (EGL display, surface, GL ES 3 calls), `src/gl.h`,
  `src/ui.cpp` and `setup/window_sdl.cpp` (GL ES mention, see the code).

## Details
- Why: the original roadmap "Context" and "Sneak King lessons": Sneak King's D3D8 HLE worked; "The HLE targets OpenGL ES 3 through
  ANGLE". the original roadmap M3: "Get ANGLE from the same pinned zip and hash that Sneak King uses. Copy the 4 DLLs next to the exe
  in `build.zig`." The Reuse map lists "ANGLE pin, DLL copy and EGL platform selection" as Sneak King's to reuse.
- EGL platform: `EGL_PLATFORM_ANGLE_TYPE_D3D11_ANGLE` by default; `RECOMP_GFX` overrides it (the original roadmap M3).
- The zip is lazy and fetched by `zig build --fetch` during setup (`setup/main.zig`, step "Download Zig and libraries").
- Zig unpacks it into `zig-pkg/` (gitignored). `third_party/angle/` in the old plan is not used.
- Blob cache: `blobInit` hands ANGLE `EGL_ANDROID_blob_cache` callbacks; files go to `shader_cache\` beside `otogi.exe`
  (`../renderer/`).
- Sneak King's `tools/sneakking.py` was the reference for the pinned fetch (the original roadmap, "Sneak King lessons").
- Commit `2f4c27d`: the Linux build takes the Khronos EGL and GL ES headers from ANGLE's zip, "as on Windows", because
  SteamOS strips the headers.

## Open
- Why a Sneak King build and not Google's release: not recorded.
- ANGLE's D3D11 backend does `glBlitFramebuffer` on the CPU (`../renderer/`): a known cost.
