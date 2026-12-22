# Fire drawn as boxes on in-between frames (sprite sheet cell step)

Area: renderer · Status: fixed · Issues: none
Stages: m013 (torches) · Updated: 2026-11-22

## Summary
Flames are sprites that step through a 32-cell sheet via a constant (c159). Blending that constant made each quad show two halves of
neighbouring cells. c159 of the particle program is now taken unblended from the newer frame.

## Where
- Host: `src/gl_hle.zig` in-between constant copy: `vsc[159]` from the newer frame when the vertex program hash is `0xA8A1DBCD`.
- Program: particle vertex program `1D94C21` (microcode hash `A8A1DBCD`).

## Details
- Fire drawn as boxes (m013 torches, 2026-11-22): a flame is one sprite of `1D94C21` whose c159 is added to its UVs
  to pick one of 32 cells (64x128) in a 2048x128 sheet (UV = v3 + c159). In-between frames blended c159 with every
  other constant, so the quad showed the right half of one cell and the left half of the next, with a hard edge
  between them: a box, not a flame. Game frames were right, which is why draw-log captures (always a game frame)
  never showed it. c159 of that program now comes from the newer frame unblended. To see an in-between frame, replay
  the final pass with `fr_prev` at t = 0.5. Other programs that step through a sheet by a constant would need the same.

## Fix
Commit `ee0692c` (Fix fire drawn as boxes on in-between frames):
```zig
// A sprite sheet's cell (the particle program's c159) is a step, not a slide.
if (d.vsi != 0 and programs.items[d.vsi - 1].hash == 0xA8A1DBCD) vsc[159] = cur.consts.items[d.vsc][159];
```

## Open
- Other programs that step through a sheet by a constant are not handled.
