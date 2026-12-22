# Title screen ripple drew nothing (issue #16)

Area: game-runtime · Status: fixed · Issues: #16
Stages: title · Updated: 2026-12-21

## Summary
The ripple on the title screen was invisible: its pixel shader constants were 0 in the definition and the game set them only through the render state. Constants now come from the render state's pixel shader block.

## Symptom
Title ripple drew nothing (issue #16).

## Where
- Guest: title-to-menu ripple quad, pixel shader `ps 1DA8040`; BUMPENVMAP stage (see `bumpenvmap-texture-mode-6.md`).
- Host: `src/d3d.zig` `psState`: word i of the render state's pixel shader block (D3DRS_PSALPHAINPUTS0 on).
- Host: `src/gl_hle.zig` `uploadUniforms`: pixel shader constants read from `d3d.psState`.

## Cause
The shader's definition holds constants of 0; the game's SetPixelShaderConstant values lived only in the render state, which the host did not read (see Details).

## Fix
Commit `ded7f84` (Draw the title screen ripple; take pixel shader constants from the render state):
```zig
+/// Word i of the render state's pixel shader block (D3DRS_PSALPHAINPUTS0 on),
+/// laid out as D3DPIXELSHADERDEF: SetPixelShader copies the definition there
+/// and SetPixelShaderConstant changes its constants.
+pub fn psState(i: u32) u32 {
+    return stateWord(128 + i);
+}
...
-        const def = &pixel_shaders.items[p.key.ps - 1].def;
+        // Constants from the render state, not the definition: SetPixelShaderConstant
+        // changes them there (the title's ripple sets its colour and fade so).
+        const ps = d3d.psState;
         var c: [16][4]f32 = undefined;
         for (0..8) |i| {
-            c[i] = argbVec(def[PsDef.constant0 + i]);
-            c[8 + i] = argbVec(def[PsDef.constant1 + i]);
+            c[i] = argbVec(ps(PsDef.constant0 + @as(u32, @intCast(i))));
+            c[8 + i] = argbVec(ps(PsDef.constant1 + @as(u32, @intCast(i))));
         }
```

## Tested
Not recorded.

## Details
- Title ripple drew nothing (issue #16): the quad is pixel shader `ps 1DA8040` (stage 0 a point-sampled V8U8 ripple, stage 1 BUMPENVMAP into the back buffer copy, BUMPENVMAT 8, stage 2 an A8 mask), colour `copy * c0 * 2`, alpha `c0.a(stage 1) * mask`. Its definition's constants are 0; the game sets them with SetPixelShaderConstant (FFFFE6E6, alpha fading out) and only the render state held them, so it was black with alpha 0 and the alpha test dropped it. Pixel shader constants now come from the render state's pixel shader block (words 0-54 from D3DRS_PSALPHAINPUTS0, a copy of the bound definition that SetPixelShaderConstant edits; checked equal to the definition for every other draw from title to m007). A recorded pushbuffer replays its draws with their recorded block, as with their recorded shader: the merge with live state otherwise mixed another shader's block in. It copies the back buffer before the frame clears, so it ripples the frame before: feedback, which smears it more each frame. Same on all three backends.

## Open
None recorded.
