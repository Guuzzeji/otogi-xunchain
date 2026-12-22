# Building on SteamOS without dev headers (SDL3, EGL, GL ES)

Area: linux · Status: fixed · Issues: #49 (PR #52) · Stages: none (milestone M8) · Updated: 2026-12-20

## Summary
SteamOS ships the SDL3, EGL and GL ES libraries but no headers, so the build could not compile. The build now takes
the headers from the SDL and ANGLE packages (as on Windows), and the launcher checks for the libraries instead.

## Symptom
The launcher stopped with `MissingLibraries` until the player unlocked the root and reinstalled packages
(see the bullet in Details for the steps).

## Where
- `build.zig`: `sdl_dir` (SDL mingw zip, `include`) and `angle.path("include")` (ANGLE zip) for Linux too.
- `setup/main.zig`: the pre-check for `libSDL3.so`, `libEGL.so`, `libGLESv2.so`.

## Fix
Commit `2f4c27d` (Build on Linux without dev packages; SteamOS needs nothing installed): the headers come from the
SDL and ANGLE zips on Linux too.
```zig
    // Headers, on Linux too: SDL3's from its official package, EGL and GL ES
    // (Khronos's) from ANGLE's. SteamOS ships the libraries but strips every
    // header (issue #49), so the system's are never needed.
    const angle = b.lazyDependency("angle", .{}) orelse return;
    const sdl_dir = (b.lazyDependency("sdl", .{}) orelse return).path("x86_64-w64-mingw32");
    gl.addIncludePath(angle.path("include"));
    sdl.addIncludePath(sdl_dir.path(b, "include"));
```

## Details
- Headers (issue #49, 2026-12-20): SteamOS ships SDL3, libEGL and libGLESv2 (with their unversioned `.so` links) but strips all of `/usr/include`, and making the root writable to add them takes `passwd`, `steamos-readonly disable`, pacman keyring setup and `pacman -S sdl3 libglvnd`. The build now takes SDL3's headers from the SDL mingw zip and the Khronos EGL/GL ES headers from ANGLE's zip on Linux too (both are plain headers: ANGLE's `eglplatform.h` uses `void *` native types on Linux unless `USE_X11`, so no X11 headers either). Headers from SDL 3.4 against SteamOS's 3.2.18 library are fine: SDL keeps its ABI and the code calls nothing newer (the link would fail if it did). The launcher's pre-check looks for `libSDL3.so`, `libEGL.so`, `libGLESv2.so` in `/usr/lib/x86_64-linux-gnu`, `/usr/lib64`, `/usr/lib`; Debian and Ubuntu put those links only in the `-dev` packages.
