# Draw cost: mesh cache for repeated model draws

Area: game-runtime · Status: fixed · Issues: #2
Stages: m001 (opening) · Updated: 2026-12-21

## Summary
Most draws repeat a mesh the title has not touched since the frame before, so converting and uploading it each time was most of a draw's cost. A draw seen twice with the same hash now gets its own GPU buffers. Measured 24.2 to 18.4 guest ms a frame.

## Symptom
Part of the draw cost in `draw-cost.md`.

## Where
- Host: `src/gl_hle.zig` "Mesh cache" block: `meshes` map keyed by a hash of the program draw's buffers.
- Host: `src/gl_hle.zig` `cacheSizes`: the mesh count reported to the debug menu.

## Cause
Nearly all draws repeat unchanged vertices too (skinning is in the vertex programs); only about 100 of the draws are recorded pushbuffers, so caching those alone would have done nothing.

## Fix
Commit `5e94eea` (Cut draw cost and draw on a second thread (issue #2) (#6)):
```zig
+// ── Mesh cache ──────────────────────────────────────────────────────────────
+// Most draws repeat a mesh the title has not touched since the frame before
+// (models are skinned and placed by their vertex programs). Converting and
+// uploading it each time, and ANGLE then streaming it into its own buffers, was
+// most of a draw's cost. A program draw is named by a hash of everything its
+// buffers depend on, the source vertices and indices included; drawn a second
+// time with the same hash, it gets buffers of its own and draws from them from
+// then on. Vertices the title rewrites every frame never repeat and keep the
+// streamed path.
+// ponytail: fixed-function (FVF) draws are not cached; they are the 2D layer,
+// few and edited per draw (extend2d). Cache them if a title draws its world so.
```

## Tested
Guest ms a frame on the development PC, d3d11, scale 1 (see `draw-cost.md`).

## Details
- 18.4: mesh cache (`gl_hle.zig`). Only about 100 of the draws are recorded pushbuffers, so caching those alone would have done nothing; nearly all the others repeat unchanged vertices too (skinning is in the vertex programs).

## Open
None recorded.
