# Shader disk cache (EGL blob cache) and first-use program build time

Area: renderer · Status: fixed · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
A GL program is built the first time a draw needs it, costing 5-10 ms. ANGLE's blob cache stores each compiled program in `shader_cache\`
beside `otogi.exe`, so later runs link it in about 1 ms.

## Where
- Host: `src/gl_hle.zig` `blobInit`: hands ANGLE the `EGL_ANDROID_blob_cache` callbacks.
- Host: `src/gl_hle.zig` `progGet`: builds a program the first time a draw needs it.
- Host: `src/gl_hle.zig` `sayShader`: logs a cache folder that cannot be written (once).
- Folder: `shader_cache\` beside `otogi.exe`, one file per blob named by ANGLE's key in hex.
- Setting: `RECOMP_SHADER_CACHE=0` turns the cache off.

## Details
- A GL program is built the first time a draw needs it (`progGet`). Measured on the dev PC (RX 6700 XT, D3D11):
  5-10 ms each, all of it in `glLinkProgram`; the first draw after costs 0.5 ms, so ANGLE does not put the
  compile off to the draw and nothing has to be drawn to finish it.
- Disk cache: `blobInit` hands ANGLE `EGL_ANDROID_blob_cache` callbacks. Every blob is one file in
  `shader_cache\` beside `otogi.exe`, named by ANGLE's key in hex. A cached program links in about 1 ms.
  The key covers driver and backend, so after an update the old files are simply never asked for; deleting
  the folder is always safe. D3D11 stores one blob a program; Vulkan stores more (its pipeline cache too).
  Both tested. `RECOMP_SHADER_CACHE=0` turns it off.

## Fix
Commit `c6ab16c` (Keep compiled shaders on disk; build the listed ones at start-up) added the cache:
```zig
extern fn eglSetBlobCacheFuncsANDROID(gl.EGLDisplay, *const fn (?*const anyopaque, isize, ?*const anyopaque, isize) callconv(.c) void, *const fn (?*const anyopaque, isize, ?*anyopaque, isize) callconv(.c) isize) void;
// ── Shader cache on disk ────────────────────────────────────────────────────
// ANGLE hands over every compiled program as a blob (EGL_ANDROID_blob_cache)
// and asks for it back by key in later runs, so a shader is compiled once per
// machine, not once per run. One file per blob in shader_cache\, beside
// otogi.exe. The key covers the driver and backend: after an update the old
// files are just never asked for.
```
Cannot-write message, commit `a7831ce` (List the whole game's shaders; log every shader build):
```zig
    if (!ok or rename(tmp, path) != 0) {
        _ = remove(tmp);
        sayShader("cannot write into shader_cache (read-only folder or full disk?); programs are compiled again next run");
```

## Tested
- Dev PC, empty cache vs cached start-up: see `shader-list.md` for the numbers.
