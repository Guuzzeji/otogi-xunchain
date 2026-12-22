# Map meshes: pushbuffer recorded at load, replayed every frame

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M4) · Updated: 2026-12-21

## Summary
Map meshes are recorded once on the host (BeginPushBuffer, setters, DrawIndexedVertices, EndPushBuffer) and replayed each frame with `RunPushBuffer`. This brought back the ground, cliffs and sky. Later fixes changed texture and cull-mode state replay.

## Where
- Guest: `RunPushBuffer` `0x254E0` (`sub_000FA6F0`); `BeginPushBuffer` `sub_000FA990`.
- Host: `src/gl_hle.zig` (records calls, state snapshot per draw, fixup of constants as pushbuffer addresses).
- Later fixes: `2b39873` (keep render states a map recording sets), `728c9d1` (keep cull mode a map recording sets), `b76156d` (replay texture settings a recording set, even unchanged).

## Fix
Commit `c7def0e` (M4 (part): input, saves, attract movie, map meshes and fog):
```c
extern void sub_000FA990_gen(void);  /* D3DDevice_BeginPushBuffer */
extern void sub_000FA6F0_gen(void);  /* D3DDevice_RunPushBuffer */
```

## Details
- Map meshes are recorded once at load (`BeginPushBuffer`, setters, `DrawIndexedVertices`, `EndPushBuffer`) and played
  every frame with `RunPushBuffer(pb, fixup)` (`0x254E0`). Draws are replaced, so the guest pushbuffer has no draws.
  `gl_hle.zig` records the calls on the host (state snapshot per draw; constants as pushbuffer addresses, which the
  fixup rewrites) and replays them in `RunPushBuffer`. This brought back the ground, cliffs and sky.
