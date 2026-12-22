# Forbidden Mansion (m001) path flipping between grass and dirt

Area: game-runtime · Status: fixed · Issues: #14
Stages: m001 · Updated: 2026-12-21

## Summary
The ground in Forbidden Mansion flipped between grass and a hard-edged dirt square as the camera turned. Map recordings now keep the render states they set, so the overlays blend as they should.

## Symptom
Forbidden Mansion (m001, story stage 1, "stage 2" to players) path flipping between grass and a hard-edged dirt square as the camera turned (issue #14).

## Where
- Guest: map recorder `0x25640` (sets ALPHABLENDENABLE, BLENDOP, SRCBLEND, DESTBLEND for materials with flag bit 0, `0x258BB`); ground program `1D93501`, pixel shader `1E91DA0`; textures 34, 77, 80.
- Host: `src/d3d.zig` `simpleStatesSet`: the simple render states a pushbuffer stretch sets, from the NV2A method table.
- Host: `src/gl_hle.zig` `recordDraw` and `replay`: a recorded draw uses the state the recording set.

## Cause
The state before BeginPushBuffer already held those values, so the replay ("recorded where it changed, live elsewhere") took the live state, which depended on what the game had set before each RunPushBuffer. The overlay then drew opaque.

## Fix
`recordDraw` scans the guest pushbuffer since the last draw for simple render state methods, and a state the recording set wins even when it equals the old value.

Commit `2b39873` (Keep render states a map recording sets; fix stage 2 path flipping to dirt):
```zig
+/// The simple render states a stretch of pushbuffer sets: bit n is state
+/// simple_first + n. Stops at anything but a method header (jump, call, return).
+pub fn simpleStatesSet(words: []align(1) const u32) u32 {
...
```
```zig
+    const r = &pb_recs.items[ri];
+    const put = d3d.mem32(d3d.mem32(d3d.DEVICE_PTR));
+    if (put > r.put) r.set |= d3d.simpleStatesSet(@as([*]align(1) const u32, @ptrCast(d3d.ptr(r.put)))[0 .. (put - r.put) / 4]);
+    r.put = put;
...
-            for (&eff, live, d.state, r.base) |*e, l, s, b| e.* = if (s != b) s else l;
+            for (&eff, live, d.state, r.base, 0..) |*e, l, s, b, i| {
+                const bit = i -% (128 + d3d.simple_first);
+                e.* = if (s != b or (bit < 32 and d.set >> @intCast(bit) & 1 != 0)) s else l;
+            }
```

## Tested
Camera turns on the path (draw logs: the overlays blended in every frame, were opaque in the bad ones before) and in m007.

## Details
- Forbidden Mansion (m001, story stage 1, "stage 2" to players) path flipping between grass and a hard-edged dirt square as the camera turned (issue #14): the ground is a grass base (pushbuffer drawing texture 34) with detail chunks and two dirt/grass overlay layers (textures 77, 80) on top, all vertex program `1D93501` / pixel shader `1E91DA0` (t0/t1 mixed by `oT3.w` = v3.z, 7 combiners). The map recorder (`0x25640`) sets ALPHABLENDENABLE 1, BLENDOP, SRCBLEND and DESTBLEND inside the recording for materials with flag bit 0 (`0x258BB`). The state before BeginPushBuffer already held those values, so the replay ("recorded where it changed, live elsewhere") took the live state, and that is whatever the game set before each RunPushBuffer: 0 when the detail chunks had just been drawn, which depends on what is in view. The overlay then drew opaque: the dirt square. Now `recordDraw` scans the guest pushbuffer since the last draw for simple render state methods (`d3d.statesSet`, NV2A method per D3DRS 57-81) and a state the recording set wins even when it equals the old value. Checked by camera turns on the path (draw logs: the overlays blended in every frame, were opaque in the bad ones before) and in m007.

## Open
None recorded.
