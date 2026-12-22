# XMV per-frame step stub (`sub_000C81A0`) said "movie ended" until M4

Area: core-game · Status: fixed (stub replaced in M4) · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
The XMV step returned "movie ended" because the movie clock never started, so the game would Sleep(2) forever. M4 runs the lifted body instead (see [xmv-movie.md](xmv-movie.md)).

## Where
- Guest: `sub_000C81A0`: per-frame XMV step; `sub_00146D25`: XMV clock.
- Host: `src/manual.zig`: `sub_000C81A0` override (the stub).

## Fix
Fix 5 of the boot fixes (see [boot-fixes.md](boot-fixes.md)):

5. `sub_000C81A0` (per-frame XMV step) returns "movie ended". XMV's clock (`sub_00146D25`) stays 0 until its decode/audio pipeline starts the clock, so it would Sleep(2) forever. M4 replaces this.

Commit `54c7c1f` (M2 (part): boot to the title/attract loop), the stub:
```zig
export fn sub_000C81A0() void {
    g_eax = 1;
    g_esp += 4; // ret
}
```
Replaced in commit `c7def0e` (M4 (part): input, saves, attract movie, map meshes and fog).

## Details
- Commit comment list item: `sub_000C81A0: XMV movie step reports the movie as ended (until M4).`
