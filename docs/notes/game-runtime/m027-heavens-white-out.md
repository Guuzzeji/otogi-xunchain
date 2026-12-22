# In the Heavens (m027) white-out

Area: game-runtime · Status: fixed · Issues: none
Stages: m027 · Updated: 2026-12-21

## Summary
The character after-image pass in In the Heavens drew a copy of the scene that CopyRects skipped, so the
glow ran away to white. CopyRects now reads any surface that has a host target.

## Symptom
In the Heavens (m027) the screen went white as the character after-image built up.

## Where
- Guest: CopyRects (`sub_000F7FC0`): copies an offscreen target into a linear texture.
- Host: `src/gl_hle.zig` `sub_000F7FC0` (CopyRects): reads the source's FBO, not only the current target.
- Host: `src/gl_hle.zig` `draw`: an offscreen target drawn from a copy, or with widened 3D, holds the whole wide view.

## Cause
CopyRects skipped any source that was not the current render target, so last frame's scene was re-added each frame (full bullet under Details).

## Fix
CopyRects reads the source surface's own FBO. Widened-3D targets are treated as wide copies.

Commit `ba3df6f` (Fix In the Heavens white-out and Tower of Water's waterfall):
```zig
-    if (src == 0 or src != render_target or dst == 0 or !ready()) return;
+    if (src == 0 or dst == 0 or !ready()) return;
+    // The source need not be the current target: m027's after-image pass copies its
+    // offscreen target after switching back to the back buffer.
+    const sd = d3d.resData(src);
+    const src_fbo = if (src == render_target) target_fbo else if (back_buffer != 0 and sd == d3d.resData(back_buffer)) fbo else for (rts.items) |r| {
+        if (r.data == sd) break r.fbo;
+    } else return sayOnce("CopyRects from a surface never rendered to skipped");
```
```zig
-    if (target_fbo != fbo) for (stage_tex) |t| if (isCopy(t)) addCopy(d3d.resData(render_target));
+    // An offscreen target holds the whole wide view like a back buffer copy when
+    // it is drawn from one, or when widened 3D is drawn into it (m027's after-images).
+    if (target_fbo != fbo and (p.key.rhw == 0 and wideNow() or for (stage_tex) |t| {
+        if (isCopy(t)) break true;
+    } else false)) addCopy(d3d.resData(render_target));
```

## Tested
Not recorded.

## Details
- In the Heavens (m027) white-out: the character after-image pass draws characters into a 640x480 target (fades it with a translucent quad each frame), switches back to the back buffer, then `CopyRects` that target into a linear texture and draws it over the screen blended and added. CopyRects only read the current target, so the copy was skipped and the texture kept last frame's full scene (the glow's back buffer copy uses the same texture); adding it back each frame ran away to white. CopyRects now reads any surface that has a host target. A target that widened 3D is drawn into counts as a wide copy, so its copy stretches across the 16:9 screen instead of being extended.

## Open
None recorded.
