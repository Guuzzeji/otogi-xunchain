# Dash attacks dropping frames on D3D11

Area: game-runtime · Status: fixed · Issues: #41
Stages: m000 · Updated: 2026-12-21

## Summary
Dash attacks dropped frames on ANGLE's D3D11 backend because the after-image depth copy was a CPU-side depth + stencil blit. It is now a depth-only shader blit.

## Symptom
Dash attacks dropping frames on D3D11 (fine on gl): 143 shown fell to 114 in m000.

## Where
- Host: `src/gl_hle.zig` `frameReplay` (the `copy` op with `depth`): the depth copy's `glBlitFramebuffer`.
- Host: `src/gl_hle.zig` `sub_000F7CF0` (SetRenderTarget): the depth copy's stencil comment.

## Cause
ANGLE's D3D11 backend does a scaled depth + stencil `glBlitFramebuffer` on the CPU (staging copies, mapped and converted), once per shown pass.

## Fix
Depth alone goes through a shader blit; the stencil copy was dropped.

Commit `5633f78` (Stop dash attacks and the F1 menu from dropping frames on D3D11):
```zig
             gl.glStencilMask(0xFF);
+            // Depth alone: ANGLE's D3D11 backend does a scaled depth + stencil blit on
+            // the CPU (staging copies, mapped: 6 ms a copy, every pass of a dash
+            // attack), depth alone with a shader (0.01 ms). See setRenderTarget.
             if (c.depth)
-                gl.glBlitFramebuffer(c.s[0], c.s[1], c.s[2], c.s[3], 0, 0, c.d[0], c.d[1], gl.GL_DEPTH_BUFFER_BIT | gl.GL_STENCIL_BUFFER_BIT, gl.GL_NEAREST)
+                gl.glBlitFramebuffer(c.s[0], c.s[1], c.s[2], c.s[3], 0, 0, c.d[0], c.d[1], gl.GL_DEPTH_BUFFER_BIT, gl.GL_NEAREST)
             else
```

## Tested
Dev PC, d3d11, m000: 143 shown fell to 114 before the change (see Details).

## Details
- Dash attacks dropping frames on D3D11 (issue #41; fine on gl): that depth copy was a scaled depth + stencil `glBlitFramebuffer`, which ANGLE's D3D11 backend does on the CPU (staging copies, mapped and converted: 6 ms each on the dev PC, once per shown pass, so 143 shown fell to 114 in m000); depth alone is a shader blit (0.01 ms). The stencil was not needed: draw log of a dash frame in m000 (stencil state added to the `[DRAW]` line for the run): shadow volumes on the back buffer (INCR/DECR), the shadow quad (NOTEQUAL 0), a stencil-only clear, then SetRenderTarget to the after-image target and Raikoh into it with stencil ALWAYS ref 1 REPLACE, mask F. So the target's starting stencil is the cleared 0 and nothing tests it.

## Open
None recorded.
