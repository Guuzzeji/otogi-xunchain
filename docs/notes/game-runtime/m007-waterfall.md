# Tower of Water (m007) waterfall

Area: game-runtime · Status: fixed (tuned by eye; game shader removed) · Issues: none
Stages: m007 · Updated: 2026-12-21

## Summary
The Tower of Water waterfall drew as shards and then as flat white. It now uses our own shader (cull off, premultiplied alpha, two flowing layers of the ripple texture) tuned against Xbox footage, and the game's own maths after the replay leak was fixed.

## Symptom
Tower of Water (m007) waterfall: strips culled to shards, or stacked layers drawn as flat white.

## Where
- Guest: vertex program `0x1D93961`; fog colour `FFBCC7D7` at `0x18170` (table `0x20A3D8`); D3D's fog setup `0xFC220`; final combiner `0x130C0300`; stage index at `0x13DAC08`.
- Host: `src/gl_hle.zig` `prepareDraw`: fog 2 (the waterfall) sets cull off and blend.
- Host: `src/gl_hle.zig` `genFs`: the waterfall fragment shader (fog 2 branch).
- Host: `src/gl_hle.zig` `uploadUniforms`: `u_flow`, the flow clock.

## Cause
The game's additive strip layers stack to flat white with fog, and the strips wind both ways while the game leaves CULLMODE on, so culling dropped half of them. The leaked render states caused the shards (see Details).

## Fix
Commit `ba3df6f` (Fix In the Heavens white-out and Tower of Water's waterfall), the first version (fog 2 keyed on the stage):
```zig
+    // Fog 2: Tower of Water's waterfall, the stage's only fogged layer added on top (m007 is
+    // story stage 7). Its strips wind both ways, so culling dropped half of them (the shards);
+    // drawn from both sides as alpha-blended sheets (premultiplied, see genFs).
+    if (k.fog != 0 and rs(.alphablendenable) != 0 and rs(.destblend) == gl.GL_ONE and mem32(0x13DAC08) == 7) {
+        k.fog = 2;
+        gl.glDisable(gl.GL_CULL_FACE);
+        gl.glBlendFunc(gl.GL_ONE, gl.GL_ONE_MINUS_SRC_ALPHA);
+    }
```

Commit `1efec06` (Retune the waterfall against Xbox footage; flow on in-between frames), the tuned shader (GLSL built as Zig strings):
```diff
         try w.writeAll(if (k.fog == 2)
             "  vec3 L = vec3(0.299, 0.587, 0.114);\n" ++
-            "  float fall = sqrt(max(v_eyez, 0.0));\n" ++
-            "  vec2 uv1 = vec2(v_t0.x, fall - u_flow.x);\n" ++
-            "  vec2 uv2 = vec2(v_t0.x * 2.0 + 0.31, fall * 0.8 - u_flow.y + 0.47);\n" ++
+            "  float fall = pow(max(v_eyez, 0.0), 0.7);\n" ++
+            "  vec2 uv1 = vec2(v_t0.x * 2.0, (fall - u_flow.x) * 3.0);\n" ++
+            "  vec2 uv2 = vec2(v_t0.x * 3.0 + 0.31, fall * 2.6 - u_flow.y * 3.0 + 0.47);\n" ++
             "  float lum = 0.5 * (dot(texture(u_tex0, uv1).rgb, L) + dot(texture(u_tex0, uv2).rgb, L));\n" ++
-            "  float edge = smoothstep(0.0, 0.15, v_eyez) * (1.0 - smoothstep(0.4, 1.0, v_eyez));\n" ++
-            "  float st = smoothstep(0.15, 0.85, v_eyez);\n" ++
-            "  float a = smoothstep(mix(-1.5, 0.0, st), mix(0.2, 0.8, st), lum) * edge;\n" ++
-            "  cur = vec4(mix(u_fogcolor.rgb, vec3(1.0), 0.9) * mix(mix(0.75, 0.4, st), 1.0, lum) * a, a);\n"
+            "  float edge = smoothstep(0.0, 0.05, v_eyez) * (1.0 - smoothstep(0.5, 1.0, v_eyez));\n" ++
+            "  float st = smoothstep(0.05, 0.7, v_eyez);\n" ++
+            "  float a = smoothstep(mix(-0.3, 0.15, st), mix(0.45, 0.95, st), lum) * edge;\n" ++
+            "  cur = vec4(a);\n"
```

Commit `b76156d` (Replay the texture settings a recording set, even unchanged; fixes stretched waterfalls) removed the fog 2 shader and its `stage7` flag, because the shader was built on the leaked state:
```zig
-    if (k.fog != 0 and rs(.alphablendenable) != 0 and rs(.destblend) == gl.GL_ONE and d.stage7) {
-        k.fog = 2;
-        gl.glDisable(gl.GL_CULL_FACE);
-        gl.glBlendFunc(gl.GL_ONE, gl.GL_ONE_MINUS_SRC_ALPHA);
-    }
```

## Tested
Compared with Xbox footage (see Details).

## Details
- Tower of Water (m007) waterfall: vertex program 0x1D93961 with fixed-function stage 0 (ripple texture x diffuse), added (SRCALPHA, ONE) as stacked strip layers, vertex fog: c158 = (-4e-6, 1), fog colour FFBCC7D7 (`0x18170`, table `0x20A3D8`); D3D's fog setup (`0xFC220`) for FOGTABLEMODE NONE is LINEAR (1, 1), and the final combiner (0x130C0300) lerps to the fog colour. The strips (triangle strips, 720 vertices, v 0 at each strip's top edge) wind both ways and the game leaves CULLMODE on, so culling here dropped about half of them: the shards. Drawn faithfully (cull off, the game's fog), the layers stack to flat white, unlike Xbox footage. So the draw (m007 is story stage 7, the stage's only fogged additive layer: fog key 2) gets our own shader instead, tuned by eye against that footage: cull off, premultiplied alpha blend, two layers of the ripple texture flowing down on a clock of our own (the game's scroll wraps at 1 and jumps if rescaled; the clock adds the part of a game frame an in-between frame is at, `fr_t`, so it flows at the shown frame rate), v mapped through a power (0.7) for falling water, whole-number u scales so the wrap round the tower is seamless; solid near the top of each strip, soft fine streaks lower, faded in over the top 5% and out over the lower half; no distance terms, so it looks the same close up.
- Waterfall retune (against footage at 1:03:43): the game's own maths without fog (texture x diffuse, added) is nearly invisible, texture x diffuse is near black and both alphas are 1. The ripple texture's rgb alone is white with dark veins: the grain the Xbox shows. So the shader draws pure white with alpha from that luminance, at 2x3 and 3x2.6 repeats (the first tuning's 1x1 gave long cloth-like streaks), threshold -0.3..0.45 at the top (solid but for the darkest grain) to 0.15..0.95 at the bottom (mist). The first tuning's 15% fade-in, then solid white, showed as a bright band at each strip's top; 5% under the solid white of the strip above does not.
- Tower of Water's own waterfall shader is gone: it was built on that leak. Its two notes above describe the leaked state (MODULATE, CULLMODE on), not the material; the "shards" were the cull leak fixed for m009. With the recorded stage states the game's own maths (SRCALPHA/ONE, fog colour FFBCC7D7, cull off) match the footage of that longplay (0:44:34 to 0:44:44, 0:45:35): the sheets do stack to flat white panels close up, textured streaks where one layer shows. In-between frames: the water program's c159 to c162 (xy) blend the short way round the wrap (`frameReplay`), or the scroll would run backwards for one game frame at each wrap.

## Open
None recorded.
