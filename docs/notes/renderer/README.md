# Renderer notes

The D3D8-to-GL ES renderer: how it works, widescreen, frame interpolation, texture filtering, settings loading, and the shader cache and list.

- [d3d-to-gl-overview.md](d3d-to-gl-overview.md): how D3D8 calls become GL ES 3 draws, and the Otogi-specific patterns.
- [xdk-symbols-rea-and-angle.md](xdk-symbols-rea-and-angle.md): XDK symbol dump, the REA PE wrapper and the pinned ANGLE build.
- [renderer-debug-knobs.md](renderer-debug-knobs.md): frame shots, draw log, GLSL dump and the pad script to stage 1.
- [renderer-known-gaps.md](renderer-known-gaps.md): palettes, fixed-function lighting, bump modes and other unimplemented D3D.
- [widescreen.md](widescreen.md): 16:9 projection, edge extension of 2D, the movie kept 4:3, the right-edge column and the bottom row.
- [pause-blur.md](pause-blur.md): the pause menu blur from a back buffer copy.
- [frame-interpolation.md](frame-interpolation.md): in-between frames from recorded draws (`RECOMP_FRAMERATE`).
- [interpolation-judder-and-pacing.md](interpolation-judder-and-pacing.md): judder, the 30-shown stall, and the flicker probe.
- [interpolation-mist-and-instance-matching.md](interpolation-mist-and-instance-matching.md): mist flicker and tree/enemy stutter from draw matching.
- [fire-sprite-sheet-boxes.md](fire-sprite-sheet-boxes.md): fire drawn as boxes on in-between frames.
- [mist-depth.md](mist-depth.md): ground mist drawing over the ground (`RECOMP_MIST_DEPTH`).
- [texture-filtering.md](texture-filtering.md): trilinear and anisotropic filtering for the world (`texture_filter`).
- [settings-ini-loading.md](settings-ini-loading.md): how `settings.ini` becomes `RECOMP_<KEY>` settings and the working directory.
- [shader-disk-cache.md](shader-disk-cache.md): the EGL blob cache in `shader_cache\` and first-use program build time.
- [shader-list.md](shader-list.md): `src/shaders.bin`, start-up `warm()`, recording and the `[SHADER]` log.
