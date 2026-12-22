# RECOMP_ASYNC_IO on by default (stream loader `sub_0007BDD0`)

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
The stream loader reads overlapped and only fills the byte count on ERROR_IO_PENDING. A synchronous completion read as 0 bytes, so the game hit its disc-error loop. The host now opens async files so they return pending, and the flag is on by default.

## Where
- Guest: `sub_0007BDD0`: stream loader (overlapped read); `sub_000137D0`: disc-error loop.
- Host: `src/main.zig`: sets `RECOMP_ASYNC_IO` and `RECOMP_VBLANK` to 1 unless already set.
- Settings / env: `RECOMP_ASYNC_IO`.

## Fix
Fix 2 of the boot fixes (see [boot-fixes.md](boot-fixes.md)):

2. `RECOMP_ASYNC_IO` on by default (`main.zig`). The stream loader `sub_0007BDD0` reads overlapped and only fills the byte count on ERROR_IO_PENDING; a synchronous completion read as 0 bytes, E_FAIL, and the disc-error loop `sub_000137D0`.

Commit `54c7c1f` (M2 (part): boot to the title/attract loop):
```zig
inline for (.{ "RECOMP_ASYNC_IO", "RECOMP_VBLANK" }) |v| {
    if (std.c.getenv(v) == null) _ = _putenv(v ++ "=1");
}
```
Commit message note: `RECOMP_ASYNC_IO: async-opened files must return STATUS_PENDING; the`.

## Details
- Same loop turns on `RECOMP_VBLANK`; see [vblank-default.md](vblank-default.md).
- The dirty-disc failure path that this loop feeds is in [dirty-disc-reads.md](dirty-disc-reads.md).
