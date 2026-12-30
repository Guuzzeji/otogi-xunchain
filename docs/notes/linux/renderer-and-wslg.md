# Linux renderer on Mesa and WSLg performance

Area: linux · Status: reference · Issues: PR #38 · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
On Linux, SDL makes the GL ES 3.0 context (EGL, not ANGLE). Under WSLg, Mesa falls back to the CPU renderer,
which is slow; forcing the D3D12 driver puts it on the GPU.

## Where
- Renderer: `src/gl_hle.zig`: `eglSetBlobCacheFuncsANDROID` looked up with `eglGetProcAddress` (shader disk cache).
- Window / context: `src/ui.cpp`, `setup/window_sdl.cpp` (SDL_HINT_VIDEO_FORCE_EGL).
- Env: `GALLIUM_DRIVER`, `MESA_D3D12_DEFAULT_ADAPTER_NAME` (WSL only).

## Fix
Commit `28c6b46` (Build and run the game natively on Linux): the GL ES context comes from SDL with EGL forced.
```zig
_ = sdl.SDL_SetHint(sdl.SDL_HINT_VIDEO_FORCE_EGL, "1");
```
The blob-cache hook is found by name, since Mesa does not export it:
```zig
const set: SetBlobCacheFuncs = @ptrCast(gl.eglGetProcAddress("eglSetBlobCacheFuncsANDROID") orelse
    return sayShader("no disk cache: eglSetBlobCacheFuncsANDROID not found; every program is compiled again each run"));
```

## Details
- Renderer: on Linux SDL makes the GL ES 3.0 context (`SDL_WINDOW_OPENGL`, `SDL_HINT_VIDEO_FORCE_EGL` so the shader cache can hook the EGL display); `angleContext` is Windows only. `eglSetBlobCacheFuncsANDROID` is looked up with `eglGetProcAddress` on both (Mesa does not export it). Mesa has `GL_EXT_depth_clamp` and S3TC.
- WSLg: Mesa falls back to llvmpipe (~21 ms a frame, still 30 game fps at 2x). `GALLIUM_DRIVER=d3d12 MESA_D3D12_DEFAULT_ADAPTER_NAME=AMD` runs it on the GPU through WSL's D3D12 (0.3 ms). Real Linux picks the GPU.
- WSL's D3D12 takes the PC's first card if none is named. On the test PC that was the built-in Intel UHD 770, where all pictures read back black, hidden window or shown, X11 or Wayland (Mesa 26.0.8, 2026-12-30); the Radeon and llvmpipe were right. `tests/e2e/run.py` therefore names the card with the most memory.

## Tested
Numbers are from WSLg, see the WSLg bullet under Details.

## Open
- llvmpipe is still too slow for the launcher's frame rate; see [launcher-frame-rate.md](launcher-frame-rate.md).
