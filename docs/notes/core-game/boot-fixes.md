# Boot fixes (M2): index of the boot-order fixes

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
The seven fixes that got the game past its boot, in boot order. Each has its own note; this one is the index.

## Where
- Lifted boot code: `src/recomp/gen/` (not in git); overrides in `src/manual.zig` and `src/gl_hle.zig`.
- Settings / env: `RECOMP_ASYNC_IO`, `RECOMP_VBLANK`, `RECOMP_AC97_READY` (all set on by `src/main.zig`).

## Details
- Fixes, in boot order:
  1. `sub_000E571D` (XAPI DVD media check): see [xapi-dvd-media-check.md](xapi-dvd-media-check.md).
  2. `RECOMP_ASYNC_IO` default on: see [async-io-default.md](async-io-default.md).
  3. `sub_000FA2A0` (D3D BlockOnTime): see [d3d-blockontime-fence.md](d3d-blockontime-fence.md).
  4. `RECOMP_VBLANK` default on: see [vblank-default.md](vblank-default.md).
  5. `sub_000C81A0` (per-frame XMV step): see [xmv-frame-step-stub.md](xmv-frame-step-stub.md).
  6. XAPI input HLE: see [xapi-input-hle.md](xapi-input-hle.md).
  7. `RECOMP_AC97_READY` default on: see [ac97-ready-default.md](ac97-ready-default.md).
