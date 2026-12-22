# Renderer known gaps: palettes, fixed-function lighting, bump textures

Area: renderer · Status: known gap · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
D3D features the renderer does not implement yet. None is used by Otogi's disc content as far as the notes show.

## Where
- Host: `src/gl_hle.zig`: P8 texture path (white), fixed-function lighting (`SetLight`), bump/dot modes, `CopyRects` downsample.

## Details
- Known gaps: palettes (P8 reads white), fixed-function lighting (SetLight not identified for 5455), bump/dot texture
  modes sample as 2D, CopyRects downsamples by nearest. Neither palettes nor fixed-function lighting is used by Otogi:
  the disc's 3219 DDS textures are DXT1/3/5 and A8R8G8B8 (its DDS loader `0x41D90` is the only palette path), and all
  FVF draws are pre-transformed (lighting is done in vertex programs). Each logs a line once if it ever shows up.

## Open
- Palettes, fixed-function lighting, bump/dot modes and nearest-neighbour `CopyRects` downsampling are not implemented.
