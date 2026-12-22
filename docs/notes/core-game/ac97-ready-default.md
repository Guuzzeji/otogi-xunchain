# RECOMP_AC97_READY on by default (sound-stream worker needs DirectSound)

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
Without the emulated APU and DirectSound the game never starts its sound-stream worker, and the main menu spins waiting on it. The flag brings up the emulated APU at boot and is on by default.

## Where
- Guest: `sub_00072DA0` (sound-stream worker, started through vtable `0x18432C`+4); `0x78037` (the menu spin).
- Host: `src/main.zig`: `RECOMP_AC97_READY` brings up the emulated APU (`mcpx_apu_init_standalone`).
- Settings / env: `RECOMP_AC97_READY`.

## Fix
Fix 7 of the boot fixes (see [boot-fixes.md](boot-fixes.md)):

7. `RECOMP_AC97_READY` on by default. Without DirectSound the game never starts its sound-stream worker
   (`sub_00072DA0`, started through vtable `0x18432C`+4), and the main menu spins in `0x78037` waiting on it.

Commit `54c7c1f` (M2 (part): boot to the title/attract loop):
```zig
if (std.c.getenv("RECOMP_AC97_READY") != null) {
    g_apu_state = mcpx_apu_init_standalone(xbox_GetMemoryBase());
    print("[BOOT] emulated APU {s}\n", .{if (g_apu_state != null) "up" else "FAILED to initialise"});
}
```
