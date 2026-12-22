# Texture filtering: trilinear and anisotropic for the world (texture_filter)

Area: renderer · Status: fixed · Issues: discussion #45
Stages: m001 (ground grass) · Updated: 2026-12-21

## Summary
`texture_filter` picks the game's own filtering, trilinear, or anisotropic 2x to 16x. It applies only to the world's textures
(samplers with a mip filter); HUD and text stay as the game set them.

## Where
- Host: `src/gl_hle.zig` `applyStages`: sets min/mag filters and anisotropy per sampler.
- Host: `src/gl_hle.zig`: reads `RECOMP_TEXTURE_FILTER` (value 0, 1 or 2 to 16).
- Setting: `texture_filter` in `settings.ini`; the settings page changes it at run time.

## Details
- Texture filtering (`texture_filter`, Discussion #45): 0 the game's own; 1 trilinear; 2 to 16 also anisotropic
  (`GL_EXT_texture_filter_anisotropic`, capped at the GPU's maximum). Applied
  in `applyStages` only to samplers the game gives a mip filter (D3D `mipfilter` != none), the world's textures:
  min filter `LINEAR_MIPMAP_LINEAR`, mag linear, the anisotropy. 2D (HUD, text, menus) has no mip filter and stays as
  the game set it. Every texture has `GL_TEXTURE_MAX_LEVEL` set to its levels, so mip filtering is safe on any. The
  value is part of the per-stage sampler key, so a change from the menu re-sets the samplers at the next draw.
  Seen in m001: the ground's grass stays sharp to the far wall at 16x, HUD and text unchanged.

## Fix
Commit `4e85be7` (Redo the pause menu for controllers; add quit buttons and texture filtering):
```zig
if (tex_filter == null) tex_filter = std.fmt.parseInt(u32, std.mem.span(std.c.getenv("RECOMP_TEXTURE_FILTER") orelse "0"), 10) catch 0;
if (hasExt("GL_EXT_texture_filter_anisotropic")) gl.glGetFloatv(0x84FF, &max_aniso); // GL_MAX_TEXTURE_MAX_ANISOTROPY_EXT
gl.glSamplerParameteri(smp, gl.GL_TEXTURE_MIN_FILTER, if (smooth) gl.GL_LINEAR_MIPMAP_LINEAR else switch (mip) {
if (max_aniso > 1) gl.glSamplerParameterf(smp, 0x84FE, if (smooth and filter > 1) @min(@as(f32, @floatFromInt(filter)), max_aniso) else 1);
```
