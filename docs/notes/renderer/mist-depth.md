# Ground mist drawing over the ground (RECOMP_MIST_DEPTH)

Area: renderer · Status: fixed · Issues: none
Stages: stages with ground mist · Updated: 2026-12-21

## Summary
The game turns ZENABLE off for about a third of its mist sprites, so they drew over ground in front. `RECOMP_MIST_DEPTH` (default on)
keeps the depth test for the mist vertex program.

## Where
- Host: `src/gl_hle.zig` `mistDepth()` (line ~1419): true for vertex program hash `A8A1DBCD` while `RECOMP_MIST_DEPTH` is not `0`; the hash is read from `programs.items[fr_d.vsi - 1].hash`.
- Host: `src/gl_hle.zig` `HostVs.hash`: names programs across runs. The version in the Fix block below is the one as first committed; `vsFind` no longer exists.
- Setting: `RECOMP_MIST_DEPTH`, `settings.ini` key `mist_depth`.
- Guest: ZENABLE render-state index 143 (StencilEnable 144 and ZBias 149 match the XbSymbol variables).

## Details
- Mist sprites (vertex program `1D94C21`, additive, Z write off) come last in the frame; the game turns ZENABLE off
  for about a third of them, so those draw over the ground in front. `RECOMP_MIST_DEPTH` (default on) keeps the depth
  test for that program (microcode hash `A8A1DBCD`; `HostVs.hash` names programs across runs). The ZENABLE index
  (143) is right: StencilEnable 144 and ZBias 149 match the XbSymbol variables.

## Fix
Commit `2f6ccef` (M5: keep the ground mist behind the ground):
```zig
/// Otogi turns the depth test off for part of its ground mist (sprites of the
/// particle program A8A1DBCD), so those patches draw over the ground in front
/// of them. Keep it on; RECOMP_MIST_DEPTH=0 gives the original.
fn mistDepth() bool {
    const S = struct {
        var on: ?bool = null;
    };
    if (S.on == null) S.on = if (std.c.getenv("RECOMP_MIST_DEPTH")) |e| e[0] != '0' else true;
    if (!S.on.? or vshader & 1 == 0) return false;
    const h = vsFind(vshader) orelse return false;
    return h.hash == 0xA8A1DBCD;
}
```
