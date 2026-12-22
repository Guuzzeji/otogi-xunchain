# Draw cost: sampler parameters rewritten on every draw

Area: game-runtime · Status: fixed · Issues: #2
Stages: m001 (opening) · Updated: 2026-12-21

## Summary
Sampler parameters were written on every draw, and ANGLE rebuilt a sampler state on each write. They are now written only when they change, and stages with no texture are skipped. Measured 26.5 to 24.2 guest ms a frame.

## Symptom
Part of the draw cost in `draw-cost.md`.

## Where
- Host: `src/gl_hle.zig` `applyStages`: sampler parameters and stages with no texture.

## Cause
ANGLE rebuilds a sampler state on every write, changed or not.

## Fix
Commit `5e94eea` (Cut draw cost and draw on a second thread (issue #2) (#6)):
```zig
+            // A stage with no texture is not sampled (genFs): its unit and sampler stay as they are.
+            const smp = samplers[st];
+            // Only this writes the samplers, so values equal to the last ones set are skipped:
+            // most draws change none, and a changed sampler costs again at the draw.
+                gl.glSamplerParameteri(smp, gl.GL_TEXTURE_WRAP_S, glWrap(sv[0]));
+                gl.glSamplerParameteri(smp, gl.GL_TEXTURE_WRAP_T, glWrap(sv[1]));
+                gl.glSamplerParameteri(smp, gl.GL_TEXTURE_WRAP_R, glWrap(sv[2]));
+                gl.glSamplerParameteri(smp, gl.GL_TEXTURE_MAG_FILTER, if (mag == 1) gl.GL_NEAREST else gl.GL_LINEAR);
+                gl.glSamplerParameterf(smp, gl.GL_TEXTURE_MIN_LOD, @floatFromInt(sv[6]));
```

## Tested
Guest ms a frame on the development PC, d3d11, scale 1 (see `draw-cost.md`).

## Details
- 24.2: sampler parameters written only when changed, stages with no texture skipped (`applyStages`). ANGLE rebuilds a sampler state on every write, changed or not.

## Open
None recorded.
