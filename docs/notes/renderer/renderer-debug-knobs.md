# Renderer debug knobs: frame shots, draw log, GLSL dump, pad script

Area: renderer · Status: reference · Issues: none
Stages: stage 1 (reached by the pad script) · Updated: 2026-12-21

## Summary
Environment variables that dump frames, draws and shaders, and the pad script that gets from boot to stage 1 for testing.

## Where
- Host: `src/gl_hle.zig`: reads `RECOMP_SHOT`, `RECOMP_GL_DRAWLOG`, `RECOMP_GL_DUMP`.
- Host: `src/main.zig`: `settings.ini` keys become `RECOMP_<KEY>` (see `settings-ini-loading.md`).

## Details
- Debug knobs: `RECOMP_SHOT=<frame>,...` writes `logs\frame_N.bmp`; `RECOMP_GL_DRAWLOG=<frame>` logs that frame's draws;
  `RECOMP_GL_DUMP=1` prints each pixel-shader program's GLSL. `RECOMP_SCALE` (1-4, default 2), `RECOMP_GFX`.
- Pad script that reaches stage 1 from boot: `RECOMP_PAD_SCRIPT=15000:start,18000:start,21000:a,23000:a,...,61000:a`
  (A every 2 s); add `70000:start` for the pause menu. `RECOMP_SHOT` frames ~1800 are in the stage.
- Debug: `touch logs\drawlog` logs the next frame's draws (and clears, replays) and saves `logs\frame_N.bmp`.
