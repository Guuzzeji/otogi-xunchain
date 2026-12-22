# Linux build and the host layer

Area: linux · Status: reference · Issues: PR #38 · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
How `zig build` picks the Linux target, which toolkit files it compiles, and where `src/host.zig` stands in for the
OS calls that Windows code made through kernel32.

## Where
- Host: `src/host.zig` `setEnv`, `mkdir`, `fcMatch`: OS calls std has no io-free form of; `gl_hle`, `input`, `debug_menu` use them.
- Build: `build.zig`: `toolkit_windows` / `toolkit_posix` lists; `mod.addCSourceFiles` picks one.
- Toolkit: `xboxrecomp/src/platform/win32_compat.c` (the only POSIX toolkit file).
- Shims: `src/linux_stubs.c`: what the left-out files would provide.
- Saves: `$XDG_DATA_HOME/Otogi` or `~/.local/share/Otogi` (`src/main.zig`, the saves path code).

## Fix
Commit `28c6b46` (Build and run the game natively on Linux): the build picks the toolkit list per OS.
```zig
mod.addCSourceFiles(.{ .root = b.path("xboxrecomp/src"), .files = if (windows) &toolkit_windows else &toolkit_posix, .flags = c_flags });
...
const toolkit_posix = [_][]const u8{"platform/win32_compat.c"};
```

## Details
- Build: `zig build` on a Linux host targets the host (Windows still defaults to x86_64-windows-gnu). Links the system's SDL3, EGL and GL ES; their headers come from the SDL mingw zip and ANGLE's zip, which hold the same headers for every OS (see "Headers" below). `toolkit_c` is split into the common set, `toolkit_windows` (D3D11, Media Foundation, GDI, raw input, XAudio2's twin) and `toolkit_posix` (`platform/win32_compat.c`). `src/linux_stubs.c` covers what the left-out files provide and Otogi never calls (the RECOMP_FB_WINDOW debug window, `mkb_merge`). ANGLE and the SDL mingw zip are lazy; Linux fetches them for the headers only.
- Host: `src/host.zig` holds the few OS calls std has no io-free form of (lock + condition, steady clock, sleep, mkdir, setenv, CPU and RAM for the debug menu); `gl_hle`, `input` and `debug_menu` use it in place of their own kernel32 externs. Paths use `/` (Windows takes it too). Saves: `$XDG_DATA_HOME/Otogi`, else `~/.local/share/Otogi`.

## Open
- The headers part of the build is in [headers-on-steamos.md](headers-on-steamos.md).
