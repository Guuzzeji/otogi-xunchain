# Guest memory layout on Linux (RECOMP_EXT_VMA)

Area: linux · Status: reference · Issues: PR #38 · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
Guest memory is addressed by offset, so it does not need the low 4 GB. On Linux the 4 GB window is set aside
with `RECOMP_EXT_VMA=1`, so the OS does not place its own maps where the device windows go.

## Where
- `src/main.zig`: sets `RECOMP_EXT_VMA` on Linux at start-up.
- Device windows above guest RAM: the reason for the 4 GB hold.

## Fix
Commit `28c6b46` (Build and run the game natively on Linux): main.zig turns the setting on when it is not already set.
```zig
if (!host.windows and std.c.getenv("RECOMP_EXT_VMA") == null) host.setEnv("RECOMP_EXT_VMA", "1");
```

## Details
- Guest memory: offset-based, so nothing needs the low 4 GB; `RECOMP_EXT_VMA=1` (set by main.zig on Linux) holds the whole 4 GB window, so device windows above guest RAM are not taken by the OS's own maps.
