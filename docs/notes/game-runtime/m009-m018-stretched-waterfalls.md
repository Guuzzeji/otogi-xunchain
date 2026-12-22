# Stretched waterfalls in The Green Cave (m009) and Golem's Ravine (m018)

Area: game-runtime · Status: fixed · Issues: #42
Stages: m009, m018 · Updated: 2026-12-21

## Summary
The falls in The Green Cave and Golem's Ravine were streaked and stretched because the replay used live texture stage states instead of the recorded ones. The fix replays the texture stage settings a recording set, even when unchanged.

## Symptom
Stretched waterfalls in The Green Cave (m009) and Golem's Ravine (m018, the same cave upside down, red).

## Where
- Guest: water program 3D4A4D8D (guest 1D93961); D3D__DirtyFlags `0x104D28`; SetTextureStageStateNotInline `0xF5D40`; flag table `0x173FD0`.
- Host: `src/d3d.zig` `takeTssDirty`, `tssFlag`: the dirty flags.
- Host: `src/gl_hle.zig` `draw`: takes the dirty bits; `recordDraw` keeps them; the replay uses the recorded value of a flagged stage state.

## Cause
The replay leaked the live texture stage states (CLAMP, COLOROP) into recorded draws. The recorder's lazy flush writes flagged stage states into the pushbuffer, and the host's replacement draws never cleared those flags.

## Fix
`draw` now takes and clears the dirty flags (`d3d.takeTssDirty`), a recording keeps the ones its draws took (`PbDraw.dirty`), and the replay uses the recorded value of a stage state whose flag was set (`d3d.tssFlag`).

Commit `b76156d` (Replay the texture settings a recording set, even unchanged; fixes stretched waterfalls):
```zig
+/// D3D__DirtyFlags. A deferred state's setter stores the value and ORs its flag
+/// in (SetTextureStageStateNotInline 0xF5D40 and the title's inlined copies);
+/// D3D's lazy flush at the next draw writes the flagged states' methods to the
+/// pushbuffer and clears the flags.
+const DIRTY_FLAGS: u32 = 0x00104D28;
+const TSS_FLAGS: u32 = 0xC0F;
...
+/// The texture stage flags set since the last draw, cleared as the lazy flush
+/// would: the draws are replaced, so nothing else clears them.
+pub fn takeTssDirty() u32 {
+    const p = ptr(DIRTY_FLAGS)[0..4];
+    const v = std.mem.readInt(u32, p, .little);
+    std.mem.writeInt(u32, p, v & ~TSS_FLAGS, .little);
+    return v & TSS_FLAGS;
+}
```
```zig
+    // The texture stage states set since the last draw: on the console this draw's
+    // lazy flush writes them, into the recording when there is one (see replay).
+    const dirty = if (d3d.state_snap == null) d3d.takeTssDirty() else 0;
```

## Tested
Compared with Xbox footage and on D3D11 and Vulkan (see Details).

## Details
- Stretched waterfalls in The Green Cave (m009) and Golem's Ravine (m018, the same cave upside down, red) (issue #42): the replay leak again, through the deferred texture stage states. The falls are recorded map meshes, program 3D4A4D8D (guest 1D93961), fixed-function, four stages: stages 0 to 2 the ripple texture (256x256 A8R8G8B8, alpha all 255) on texture coordinates 0 to 2, stage 3 a white texture whose alpha is the foam (0 at the left and right edges); each stage BLENDTEXTUREALPHA(texture, current), alpha SELECTARG2 (diffuse) then MODULATE with stage 3's; oTn = v(3+n) + c(63+n), four scrolls in v that the game wraps at 1; address WRAP. The recorder sets these stage states inside the recording to the values they already had at BeginPushBuffer (draw log: recorded address 1,1, base 1,1, live 3,3; recorded COLOROP 14, live 2 or 4), so the replay took the live ones: CLAMP left by an earlier draw (v runs -0.8 to 0.55 plus the scroll, so one row of the ripple texture smeared down each fall) and whatever COLOROP was live. On the console the recorded draw's lazy flush writes every stage state whose dirty flag is set into the pushbuffer. D3D__DirtyFlags is `0x104D28`: SetTextureStageStateNotInline (`0xF5D40`) and the title's inlined setters OR in 1 << stage for ADDRESSU to ALPHAKILL, 0x800 (combiners) for COLOROP to RESULTARG, 0x400 for TEXTURETRANSFORMFLAGS (table `0x173FD0`); later types write their methods at once. Our draws replace D3D's, so nothing cleared the flags: `draw` now takes and clears those bits (`d3d.takeTssDirty`), a recording keeps the ones its draws took (`PbDraw.dirty`), and the replay uses the recorded value of a stage state whose flag was set (`d3d.tssFlag`). Checked against Xbox footage (youtube OR9hfZnZQc8, 0:53:51 and 0:56:15): same streaky white falls; D3D11 and Vulkan; m018's opening shot.
- The same leak elsewhere, counted by logging each stage state word the dirty rule changes (recorded equal to the base, flag set, live different) while visiting stages: none in m000, m004, m008, m012; the water program's COLOROP/ALPHAOP and arguments in m002, m003, m005, m006, m020 (recorded BLENDTEXTUREALPHA, MODULATE or ADD per stage where the live state had MODULATE or DISABLE); address WRAP against a live CLAMP in m003, also on the ground program 1D93501. Seen: m006's sea was a flat grey sheet and now has its waves; the other views compared the same before and after. Issue #41's stretched textures in Palace of Gold (m004, v0.8) are not this: m004 draws the same with and without the rule (opening scene and the first hall), and already drew right on 0.13.

## Open
None recorded here (see `m009-green-cave-ceiling.md` for what is still not covered).
