# Draw cost: pushbuffer kick waiting on the PFB flush bit

Area: game-runtime · Status: fixed · Issues: #2
Stages: m001 (opening) · Updated: 2026-12-21

## Summary
The guest's D3D pushbuffer kick (`sub_000FA0C0`) spun waiting for a flush bit that the ack thread clears once a millisecond. The host hook writes PUT and returns. Measured 28-31 to 26.5 guest ms a frame.

## Symptom
Part of the draw cost in `draw-cost.md` (guest ms a frame on the 2,660-draw part of m001's opening).

## Where
- Guest: `sub_000FA0C0`: the D3D pushbuffer kick (ecx = device).
- Host: `src/manual.zig` `sub_000FA0C0`: writes PUT and returns; the recording (0x2000) and wait-for-idle paths keep the original body.

## Cause
The original sets the PFB flush bit and spins until the GPU clears it; the nv2a-ack thread clears it once a millisecond, and the ring fills several times a frame. Nothing executes the pushbuffer on the host.

## Fix
Commit `5e94eea` (Cut draw cost and draw on a second thread (issue #2) (#6)):
```zig
+/// D3D pushbuffer kick (ecx = device). The original sets the PFB flush bit and
+/// spins until the GPU clears it, then writes PUT. Here the nv2a-ack thread
+/// clears it once per millisecond, and the ring fills several times a frame:
+/// 17% of the guest thread in a 2,400-draw scene. Nothing executes the
+/// pushbuffer, so write PUT and return, leaving the registers as the original
+/// does. The recording (0x2000) and wait-for-idle paths keep the original body.
+extern fn sub_000FA0C0_gen() void;
+export fn sub_000FA0C0() void {
+    const dev = g_ecx;
+    const flags = mem32(dev + 8).*;
+    if (flags & 0x2000 != 0 or mem32(0x104D20).* != 0) return sub_000FA0C0_gen();
+    g_edx = mem32(if (flags & 4 != 0) dev + 0x358 else dev).* & 0x0FFFFFFF;
+    g_ecx = mem32(dev + 0x1800).*;
+    mem32(g_ecx + 0x40).* = g_edx;
+    g_eax = 0;
+    g_esp += 4; // ret
+}
```

## Tested
Guest ms a frame on the development PC, d3d11, scale 1, 2,660-draw part of m001's opening (see `draw-cost.md`).

## Details
- 26.5: `sub_000FA0C0`, the D3D pushbuffer kick, waited on a PFB flush bit the nv2a-ack thread clears once a millisecond; the ring fills several times a frame. Hooked in `manual.zig` to write PUT and return.

## Open
None recorded.
