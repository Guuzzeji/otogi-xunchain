# Launcher frame rate and CPU use on llvmpipe

Area: linux · Status: known gap · Issues: PR #38 · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
The launcher caps its own frame rate at 60 (10 in the background). That does not help on llvmpipe, where the
page itself costs too much CPU per frame. On the GPU through WSL's D3D12 driver the same page is cheap.

## Where
- `setup/window_sdl.cpp`: the frame cap (`SDL_GetWindowFlags` / `SDL_GetTicksNS` loop).
- Env: `GALLIUM_DRIVER=d3d12` (WSL GPU; see [renderer-and-wslg.md](renderer-and-wslg.md)).

## Fix
Commit `c335f46` (Cap the Linux launcher's frame rate; say how to use the GPU in WSL): the frame cap now sleeps.
```cpp
    // At most 60 frames a second, 10 in the background: V-sync does not always
    // hold, and a spinning launcher takes every core. (On llvmpipe, Mesa's CPU
    // renderer, a frame alone costs ~170 ms of CPU at 1280x860: ~18 a second.)
    static Uint64 last;
    const Uint64 frame_ns = SDL_GetWindowFlags(window) & SDL_WINDOW_INPUT_FOCUS ? 16666667 : 100000000;
    const Uint64 now = SDL_GetTicksNS();
```

## Details
- Launcher frame rate: capped at 60 (10 unfocused) by sleeping, as V-sync does not always hold. On llvmpipe (WSLg's default) a frame costs ~170 ms of CPU across ~3 cores (the hero's mask-image layer, 2x MSAA layers at 1280x860): 18 fps, ~315% CPU, whatever the cap. On the GPU (`GALLIUM_DRIVER=d3d12`) 29% of one core. The first full build in WSL from an empty folder took 7 min 20 s (lift 4.6 min, compile 1.7 min with -j1), launcher running meanwhile.
