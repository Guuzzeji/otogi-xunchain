# Frame interpolation (RECOMP_FRAMERATE): in-between frames from recorded draws

Area: renderer · Status: reference · Issues: #1, #15
Stages: stage 1 (tested at 30 game / 60 and 120 shown) · Updated: 2026-12-21

## Summary
The logic still steps at 30 Hz; the render thread draws extra in-between frames by blending each recorded draw's constants and
transforms from the previous frame. `RECOMP_FRAMERATE` sets the shown rate (default the monitor's refresh rate; 30 is off).

## Where
- Host: `src/gl_hle.zig` `frInit`, `renderThread`, `frameMatch`, `applyStages`: recording, blending and the render thread.
- Host: `src/gl_hle.zig` `fr_pass_ms`: running cost of one in-between frame; `fr_prev` is the previous frame's record.
- Host: `src/pacer.zig` `cost()`: the running cost average (see `interpolation-judder-and-pacing.md`).
- Setting: `RECOMP_FRAMERATE`, `RECOMP_FPS=1` (prints game and shown fps).

## Details
- Frame interpolation (`RECOMP_FRAMERATE`, default the refresh rate of the window's monitor; 30 is off):
  the logic still steps once per 30 Hz frame. Each frame's draws and clears are recorded (state block, textures,
  shaders, vertex/index copies, vertex shader constants, transforms); the render thread draws the frame again at in-between
  times inside its slot with constants and transforms blended from the previous frame's matching draw (same
  shader/texture/stream/count, n-th occurrence), and shows the real frame at the slot's end (one frame of latency, and one for the hand-over).
  CPU-written vertices (particles, 2D) do not blend. `RECOMP_FPS=1` prints game and shown frames per second.
  Tested: 30 game / 60 and 120 shown in stage 1.
- The mesh cache counted an in-between replay as a mesh's second sighting, so with interpolation on every new mesh got
  buffers at once; it now waits for a later game frame.

## Fix
Introduced in commit `39f66b5` (M5: pause blur fix, frame interpolation); the render thread arrived in `5e94eea`
(Cut draw cost and draw on a second thread (issue #2) (#6)), which moved `swapInterp` into `renderThread`:
```diff
-fn swapInterp() void {
-    if (fr_on) return swapInterp();
+fn renderThread() void {
```
