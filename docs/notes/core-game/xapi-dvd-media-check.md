# XAPI DVD media check (`sub_000E571D`) returns success

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
The game's DVD media check asked for the disc's security sector, which an ISO does not have. The host stub returns success.

## Where
- Guest: `sub_000E571D`: XAPI DVD media check.
- Host: `src/manual.zig`: `sub_000E571D` override.

## Fix
Fix 1 of the boot fixes (see [boot-fixes.md](boot-fixes.md)):

1. `sub_000E571D` (XAPI DVD media check) returns success. Cert+0x1D8 bit 0 asks for the security sector (READ DVD STRUCTURE), which an ISO lacks; it retried 5x and rebooted to the dashboard.

Commit `54c7c1f` (M2 (part): boot to the title/attract loop):
```zig
export fn sub_000E571D() void {
    g_eax = 0;
    g_esp += 4; // ret
}
```

## Details
- Cert+0x1D8 bit 0 is the flag; the read it asks for is READ DVD STRUCTURE on the security sector.
