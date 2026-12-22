# Zig UBSan for C off (`sanitize_c = .off`)

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
Zig Debug enables UBSan for the lifted C, and its alignment check fires on the 4-byte-aligned guest structs. `build.zig` turns it off.

## Where
- Build: `build.zig`: `sanitize_c = .off`.

## Fix
Commit `54c7c1f` (M2 (part): boot to the title/attract loop):
```zig
.sanitize_c = .off, // guest structs are 4-byte aligned; UBSan alignment checks fire on every one
```

## Details
- `build.zig` sets `sanitize_c = .off`: Zig Debug enables UBSan for C, and its alignment check fires on 4-byte-aligned guest structs.
