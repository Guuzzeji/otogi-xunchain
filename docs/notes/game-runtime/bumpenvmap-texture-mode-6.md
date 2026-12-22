# BUMPENVMAP (texture mode 6)

Area: game-runtime · Status: reference · Issues: none
Stages: title (title-to-menu ripple) · Updated: 2026-12-21

## Summary
How the host draws BUMPENVMAP: the previous stage's V8U8 texel is read as a signed (du, dv), turned by BUMPENVMAT and added to the texture coordinates. Used by the title-to-menu ripple.

## Symptom
None on its own; the title ripple depends on it (see `title-ripple.md`).

## Where
- Host: `src/gl_hle.zig` `genFs`: the BUMPENVMAP stage (`sgn8` of the previous stage's gb, `u_bump`).
- Host: `src/gl_hle.zig` `progBuild` / `uploadUniforms`: `u_bump`, the four BUMPENVMAT values per stage.
- Settings / env: none.

## Cause
Not applicable (reference).

## Fix
Commit `227377a` (M4: 30 fps pacing, bump mapping, render-target depth, ack-thread CPU):
```glsl
+            // BUMPENVMAP: the previous stage's texel is a signed (du, dv), V8U8 with
+            // U in byte 0 (G here), turned by this stage's BUMPENVMAT and added to
...
+  { vec2 d = sgn8(R[..].gb); vec4 m = u_bump[..];
```
```zig
+        if (p.u_bump >= 0) {
+                m[i] = .{ @bitCast(d3d.tss(s, .bumpenvmat00)), @bitCast(d3d.tss(s, .bumpenvmat01)), @bitCast(d3d.tss(s, .bumpenvmat10)), @bitCast(d3d.tss(s, .bumpenvmat11)) };
+            gl.glUniform4fv(p.u_bump, 4, @ptrCast(&m));
```

## Tested
Not recorded.

## Details
- BUMPENVMAP (texture mode 6), used by the title-to-menu ripple: the previous stage's V8U8 texel read as signed (du, dv) even without COLORSIGN, turned by BUMPENVMAT and added to the coordinates (in texels for linear textures).

## Open
See `pushbuffer-replay-gaps.md` (BUMPENVMAP_LUM and the dot-product texture modes still sample as 2D).
