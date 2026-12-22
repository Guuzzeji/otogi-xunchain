# Re-lifting after editing `seeds/manual.h`

Area: core-game · Status: reference · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
`seeds/manual.h` lists the functions the host replaces or wraps. After changing it, re-lift the game; the overrides live in the Zig and GL host files.

## Where
- Seeds: `seeds/manual.h` (replaced and wrapped functions; see its header).
- Host: `src/manual.zig`, `src/gl_hle.zig`: `export fn sub_XXXXXXXX` overrides.
- Lifter: `xboxrecomp/` (`recomp` step with `--exclude-manual`).

## Details
- Re-lift after changing `seeds/manual.h` (replaced and wrapped functions; see its header):
  `recomp ../game/default.xbe --all --split 250 --gen-dir ../src/recomp/gen --exclude-manual ../seeds/manual.h` (~40 s).
  Overrides live in `src/manual.zig` and `src/gl_hle.zig` as `export fn sub_XXXXXXXX`.
