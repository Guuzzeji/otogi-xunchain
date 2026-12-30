# XMV attract-mode movie (`otogi_us_promo.xmv`) plays through the host

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M4) · Updated: 2026-12-30

## Summary
The attract-mode trailer (`otogi_us_promo.xmv`, title idle about 25 s) runs the lifted movie step. It decodes to a YUY2 texture, draws it into an offscreen target, then draws that to the screen. `RECOMP_NO_MOVIE=1` skips it.

## Where
- Guest: `sub_000C81A0` (XMV movie step, lifted body); `0xF8F80` (`DrawVerticesUP`); `0x1067D4` (back-buffer surface).
- Host: `src/gl_hle.zig` (`DrawVerticesUP` replacement, YUY2/UYVY decode); `src/manual.zig` (`sub_000C81A0` lifted body).
- Settings / env: `RECOMP_NO_MOVIE=1`.
- Commit: `c7def0e` (M4 (part): input, saves, attract movie, map meshes and fog).

## Fix
Commit `c7def0e` (M4 (part): input, saves, attract movie, map meshes and fog):
```c
extern void sub_000C81A0_gen(void);  /* game: XMV movie step (RECOMP_NO_MOVIE skips) */
void sub_000F8F80(void) {}           /* D3DDevice_DrawVerticesUP: replaced */
```

## Details
- Movie: `otogi_us_promo.xmv` is the attract-mode trailer (title idle ~25 s), not an intro. `sub_000C81A0` now runs the
  lifted body (`RECOMP_NO_MOVIE=1` skips). It decodes to a YUY2 texture and draws it with `DrawVerticesUP` into an
  X8R8G8B8 render target, then draws that target to the screen. Needed:
  - `DrawVerticesUP` (`0xF8F80`) replaced; YUY2/UYVY textures decoded (BT.601, as xemu).
  - Offscreen render targets: see [offscreen-render-targets.md](offscreen-render-targets.md).
    The back buffer is the surface the device sets first (`0x1067D4`; Swap rotates its Data). The old device+0x1A14
    read was garbage on 5455.

- Under the test harness its clock stands still inside a tick, and the movie waits there: Sleep (`sub_000E2BB0`) called
  from `0xC82C6` and `0x1463F5`, and `sub_001466A8` (XMVDecoder_GetNextFrame) until it has a frame. `src/manual.zig`
  moves the clock at each. It starts at about tick 1506.

## Tested
2026-12-30, issue #9: `test_trailer_sides_are_clean` takes a picture every 20 ticks for 200 ticks: black sides at the
4:3 edges, no smear, same pictures in two runs. The black sides came with commit `d12b13d`.
