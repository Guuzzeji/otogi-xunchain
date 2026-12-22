# D3D8-to-GL ES renderer overview

Area: renderer · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
How the game's D3D8 calls become GL ES 3 draws, and the Otogi-specific patterns the port has to handle.
Start here, then follow the links to the topic notes in this folder.

## Where
- Guest side: `src/d3d.zig`: D3D8 entry points the lifted game calls; setters are wrapped and mirror state.
- GL side: `src/gl_hle.zig`: draws, `Clear` and `Swap` in GL ES 3; GLSL generated per state key (`progGet`, `genVs`, `genFs`, `applyStages`).
- Projections: `src/manual.zig`: hand-written overrides, including the widened projection (see `widescreen.md`).
- Guest globals (XDK 5849): `D3D_g_RenderState` `0x104F30`, `D3D_g_DeferredTextureState` `0x104D30`, `D3D_g_pDevice` `0x1051C8`.

## Details
- `src/gl_hle.zig` (GL side) and `src/d3d.zig` (guest side) port Sneak King's `gl_hle.c`/`d3d_hle_shared.h`:
  wrapped setters mirror state, draws/Clear/Swap are done in GL ES 3, GLSL is generated per state key.
- Otogi-specific:
  - Most 2D is drawn by the title itself between `BeginPush`/`EndPush`: `SET_BEGIN_END` + `INLINE_ARRAY` quads in the
    current FVF. `EndPush` decodes them.
  - Text and several effects use pixel shaders (register combiners); `CreatePixelShader` keeps each
    `D3DPIXELSHADERDEF`, translated to GLSL after the toolkit's `nv2a_combiner.c`.
  - Every menu frame `CopyRects` copies the back buffer into a 640x480 linear ARGB texture (a desaturate/tint post
    effect draws it back). The back buffer is GPU-only: the copy is a GPU blit into a host target the texture then samples,
    read back into guest memory only when the game locks the surface (see Render thread under Draw cost).
  - `SetViewport` passes 0x7FFFFFFF for "the whole target"; clamped to 640x480 as D3D does.
  - Swap is held to 60 Hz: nothing else paces it, and the title otherwise runs ~1000 fps.
  - A8 textures read RGB as 1 (as xemu); `G8B8` maps as xemu does.
- `RECOMP_SCALE` (1-4, default 2) was already done in M3: back buffer, offscreen targets, viewport and clear rects scale.

## Open
- Render thread and draw cost are described in `interpolation-judder-and-pacing.md` and `frame-interpolation.md`; the
  "Render thread under Draw cost" section referred to above is not in this folder yet.
