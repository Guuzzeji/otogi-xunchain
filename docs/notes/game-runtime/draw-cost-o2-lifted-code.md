# Draw cost: lifted game code built at -O2

Area: game-runtime · Status: fixed · Issues: #2
Stages: m001 (opening) · Updated: 2026-12-21

## Summary
The lifted C of the game was compiled at `-O1`; it is now `-O2`. Measured 18.4 to 16.1 guest ms a frame.

## Symptom
Part of the draw cost in `draw-cost.md`.

## Where
- Build: `build.zig` `addGenerated`: the C flags for `src/recomp/gen`.

## Cause
Lifted game code was built with `-O1`.

## Fix
Commit `5e94eea` (Cut draw cost and draw on a second thread (issue #2) (#6)):
```zig
-    mod.addCSourceFiles(.{ .root = b.path("src/recomp/gen"), .files = files.items, .flags = &.{ "-std=gnu11", "-O1", "-fno-strict-aliasing", "-fwrapv", "-w" } });
+    mod.addCSourceFiles(.{ .root = b.path("src/recomp/gen"), .files = files.items, .flags = &.{ "-std=gnu11", "-O2", "-fno-strict-aliasing", "-fwrapv", "-w" } });
```

## Tested
Guest ms a frame on the development PC, d3d11, scale 1 (see `draw-cost.md`).

## Details
- 16.1: lifted code at `-O2` (was `-O1`).

## Open
None recorded.
