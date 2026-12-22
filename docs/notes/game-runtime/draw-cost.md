# Draw cost: guest CPU time per frame (issue #2)

Area: game-runtime · Status: fixed (CPU-bound on the guest thread; fewer draws would need batching) · Issues: #2
Stages: m001 (opening), all 29 stages measured · Updated: 2026-12-21

## Summary
Stage 2 (m001) ran at 15 fps on a 15 W laptop because of guest CPU time per draw. The fixes below cut guest ms per frame by about half on most stages; the render thread then draws the frame (see `render-thread.md`).

## Symptom
Report: a 15 W laptop (i5-1035G1) at 15 fps on stage 2 (m001), 3,080 draws and 62-69 ms of guest work a frame. CPU-bound on the guest thread; resolution and backend make no difference.

## Where
- Guest: `sub_000FA0C0` (D3D pushbuffer kick), see `draw-cost-pfb-flush-wait.md`.
- Host: `src/gl_hle.zig` `applyStages`, `progGet`, mesh cache; `src/manual.zig`; `build.zig` (lifted C flags); `xboxrecomp/tools/recomp/lifter.py` (APU register access).
- Settings / env: `RECOMP_FPS=1` prints guest ms and draws every 5 s.

## Cause
Guest ms per frame was dominated by the draw path: the pushbuffer kick waiting on a flush bit, sampler state rebuilt on every draw, unchanged meshes re-uploaded each draw, and DirectSound's APU register accesses faulting into the register model.

## Fix
Commit `5e94eea` (Cut draw cost and draw on a second thread (issue #2) (#6)): the fixes below are all in this commit. Its stat:
```
 build.zig                                      |    2 +-
 src/gl_hle.zig                                 | 1781 ++++++++++++++++------
 src/manual.zig                                 |   40 +-
 xboxrecomp/src/apu/apu_mmio_hook.c             |   12 +
 xboxrecomp/tools/recomp/lifter.py              |   16 +
```
Each step has its own note: `draw-cost-pfb-flush-wait.md`, `draw-cost-sampler-state.md`, `draw-cost-mesh-cache.md`, `draw-cost-o2-lifted-code.md`, `draw-cost-progget-last-program.md`, `draw-cost-apu-register-calls.md`. The second thread is `render-thread.md`.

## Tested
All 29 stages, old against new, busiest 5 s of the first 45 s after a warp: 33% to 61% less guest ms on every stage, about half on most. The heaviest (m003, m005, m014, m016, m017, m019, m021) were 29-36 ms and are 13-20. Nothing here is per stage, so there is no switch.

## Details
- Bench: load a save, cheat `warp 1`, let m001's opening play; `RECOMP_FPS=1` prints guest ms and draws every 5 s.
- Development PC, d3d11, scale 1, at the 2,660-draw part of the opening, guest ms a frame after each step:
  - 28-31 as it was.
  - 26.5: see `draw-cost-pfb-flush-wait.md`.
  - 24.2: see `draw-cost-sampler-state.md`.
  - 18.4: see `draw-cost-mesh-cache.md`.
  - 16.1: see `draw-cost-o2-lifted-code.md`.
  - 16.0: see `draw-cost-progget-last-program.md`.
  - 13.3 (from 15.2 the day it was measured): see `draw-cost-apu-register-calls.md`.
- Measured and left out: skipping unchanged uniform uploads (0.3 ms at best), a no-error EGL context (0.1 ms, and it makes a bad guest state value undefined behaviour).

## Open
- What is left: about 5 in ANGLE's draw call itself (2 us a draw), 3 in the rest of `draw`, the rest guest code. Fewer draws would need batching.
