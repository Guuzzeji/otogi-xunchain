# Fog: FOGTABLEMODE NONE, unwritten oFog and NaN factors

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M4) · Updated: 2026-12-21

## Summary
With `FOGTABLEMODE` NONE the vertex program's `oFog.x` is the fog factor itself. A NaN or an unwritten oFog reads as no fog, which fixed the Crimson King's red mane.

## Where
- Guest: `c158` (Otogi writes `1 - z/70000`; character shaders get c158 = -inf,NaN); strand hair shader `D730B1B8`.
- Host: `src/gl_hle.zig` (fog factor, `GL_EXT_depth_clamp` on).
- Commit: `c8ff907` (Draw the Crimson King's mane in red; an unwritten oFog means no fog).

## Fix
Commit `c8ff907` (Draw the Crimson King's mane in red; an unwritten oFog means no fog):
```glsl
// NONE (Otogi writes 1 - z/far). A NaN factor reads as no fog, as on the NV2A, and so
// does a program that never writes oFog (the strand hair, D730B1B8: at 0 the Crimson
```

## Details
- Fog: with `FOGTABLEMODE` NONE the vertex program's `oFog.x` is the factor itself (Otogi writes `1 - z/70000` from
  c158); NaN reads as no fog (character shaders get c158 = -inf,NaN). A pixel shader without a final combiner gets
  D3D's default one, which applies fog. `GL_EXT_depth_clamp` is on (the NV2A clamps depth rather than clipping).
