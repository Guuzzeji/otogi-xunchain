# RECOMP_VBLANK on by default (vblank interrupts from the toolkit tick)

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
Vblank interrupts come from the toolkit tick (about 40 Hz), so D3D and the game get frame ticks. The flag is on by default.

## Where
- Host: `src/main.zig`: sets `RECOMP_VBLANK` to 1 unless already set (same loop as async I/O).
- Settings / env: `RECOMP_VBLANK`.

## Fix
Fix 4 of the boot fixes (see [boot-fixes.md](boot-fixes.md)):

4. `RECOMP_VBLANK` on by default; vblank interrupts come from the toolkit tick (~40 Hz, 600 in 15 s).

Commit `54c7c1f` (M2 (part): boot to the title/attract loop). The loop is shown in [async-io-default.md](async-io-default.md):
```zig
inline for (.{ "RECOMP_ASYNC_IO", "RECOMP_VBLANK" }) |v| {
    if (std.c.getenv(v) == null) _ = _putenv(v ++ "=1");
}
```

## Details
- Commit comment: `RECOMP_VBLANK: vblank interrupts, so D3D and the game get frame ticks.`
- Since `RECOMP_DISPATCH_GATE` is on by default the vblanks come from the toolkit's 60 Hz schedule (600 in 10 s), not the tick; see [dispatch-gate-default.md](dispatch-gate-default.md).
