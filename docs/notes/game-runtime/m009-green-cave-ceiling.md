# The Green Cave (m009) missing its ceiling

Area: game-runtime · Status: fixed · Issues: #14
Stages: m009 (story stage "stage 10") · Updated: 2026-12-21

## Summary
The Green Cave was missing its ceiling, showed a white sky through it, and had walls reduced to brown slabs. The map recorder's CULLMODE was replayed live; the complex render states now count as recorded.

## Symptom
The Green Cave (m009, "stage 10" to players; the hub's stage menu names it) missing its ceiling, a white sky showing through, and walls reduced to brown slabs (issue #14).

## Where
- Guest: map recorder `SetRenderState_CullMode` (`0x25AD1`), NONE for the cave's inward-facing chunks.
- Host: `src/d3d.zig` `statesSet`, `complex_methods`: the complex states that write a method of their own.
- Host: `src/gl_hle.zig` `replay`: a recorded draw uses the state the recording set.

## Cause
The recorder calls `SetRenderState_CullMode` inside the recording (`0x25AD1`; NONE for the cave's inward-facing chunks), the value it had at BeginPushBuffer, so the replay used the live cull mode (CCW, left by the draw before) and dropped the ceiling and the inner faces of the walls.

## Fix
`statesSet` also knows the complex states that write a method of their own, read from each setter in the title. ZWRITEENABLE and FOGENABLE stay live on purpose.

Commit `728c9d1` (Keep cull mode a map recording sets; fix stage 10 cave ceiling):
```zig
+/// Complex render states with a method of their own (read from each
+/// SetRenderState_X in the title): CULLMODE always writes cull enable (0x308),
+/// then the face to cull when it is not NONE.
+const complex_methods = [_]struct { u32, Rs }{
+    .{ 0x308, .cullmode },      .{ 0x39C, .cullmode },     .{ 0x3A0, .frontface },        .{ 0x30C, .zenable },
+    .{ 0x32C, .stencilenable }, .{ 0x370, .stencilfail },  .{ 0x2A8, .fogcolor },         .{ 0x328, .vertexblend },
+    .{ 0x38C, .fillmode },      .{ 0x390, .backfillmode }, .{ 0x3A4, .normalizenormals },
+};
...
+            for (complex_methods) |cm| if (cm[0] == m) {
+                set |= @as(u128, 1) << @intCast(@intFromEnum(cm[1]) - simple_first);
             };
```

## Tested
Checked in m009 (D3D11 and Vulkan), m000, m001, m007 (see Details).

## Details
- The Green Cave (m009, "stage 10" to players; the hub's stage menu names it) missing its ceiling, a white sky showing through, and walls reduced to brown slabs (issue #14): the same replay leak, through CULLMODE. The recorder calls `SetRenderState_CullMode` inside the recording (`0x25AD1`; NONE for the cave's inward-facing chunks), the value it had at BeginPushBuffer, so the replay used the live cull mode (CCW, left by the draw before) and dropped the ceiling and the inner faces of the walls. Found by replaying with all recorded render states (fixed it), then by group and by index; none of the textures were wrong (dumped: t0 mossy rock, t1 green rock, t2 a 32x32 black additive layer). `d3d.statesSet` now also knows the complex states that write a method of their own, read from each setter in the title: CULLMODE 0x308 (always) and 0x39C, FRONTFACE 0x3A0, ZENABLE 0x30C, STENCILENABLE 0x32C, STENCILFAIL 0x370, FOGCOLOR 0x2A8, VERTEXBLEND 0x328, FILLMODE 0x38C, BACKFILLMODE 0x390, NORMALIZENORMALS 0x3A4 (the mask is a u128 over D3DRS 57-149). Left live on purpose, as the Xbox does: ZWRITEENABLE and FOGENABLE, which the replay caller `0x254E0` sets per object before each RunPushBuffer and the recorder does not touch (forcing the recorded Z write off showed the pillar hall through the cave wall). Still not covered: deferred states (fog enable, texture stages) and ZBIAS/TEXTUREFACTOR set to the value they had. Checked in m009 (D3D11 and Vulkan), m000, m001, m007.

## Open
- Still not covered: deferred states (fog enable, texture stages) and ZBIAS/TEXTUREFACTOR set to the value they had (see Details).
