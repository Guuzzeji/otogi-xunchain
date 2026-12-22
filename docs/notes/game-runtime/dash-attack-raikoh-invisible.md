# Raikoh invisible in dash attacks

Area: game-runtime · Status: fixed (ghost only; stencil still open) · Issues: discussion #18
Stages: none recorded · Updated: 2026-12-21

## Summary
Raikoh vanished during his dash attacks because his after-image target had its own, never-cleared depth buffer. It now starts from a copy of the back buffer's depth; he shows as a faint ghost.

## Symptom
R with B or Y, all backends and frame rates, game frames too: Raikoh is invisible during the dash; only his shadow and sword trail show.

## Where
- Guest: after-image target `0x80D62000` (640x480); Z surface `0x10681C` (the back buffer's own); copy target `0x80AD5000`.
- Host: `src/gl_hle.zig` `sub_000F7CF0` (SetRenderTarget): starts a target's depth from a copy of the back buffer's.
- Host: `src/gl_hle.zig` `frameReplay` (the `copy` op with `depth`).

## Cause
The after-image target had its own depth buffer, which nothing cleared, so every character draw failed the depth test (see Details).

## Fix
The target's depth starts as a copy of the back buffer's depth, through a `copy` op with `depth`.

Commit `abc49ab` (Fix Raikoh vanishing in dash attacks; give the after-image target the scene's depth):
```zig
+var back_z: u32 = 0; // Data of the Z surface set with it
...
+    const zd = if (z != 0) d3d.resData(z) else 0;
+    if (s == back_buffer) back_z = zd;
...
+        if (zd != 0 and zd == back_z) {
+            // Widened 3D fills the target as it fills the back buffer; otherwise its 4:3 middle.
+            const off = if (wideNow()) 0 else (bbw() - 640) / 2 * scale;
+            build.ops.append(alloc, .{ .copy = .{ .src = 0, .s = .{ @intCast(off), 0, @intCast(bbw() * scale - off), @intCast(480 * scale) }, .dst = target_rt, .d = .{ @intCast(dims.w * scale), @intCast(dims.h * scale) }, .depth = true } }) catch @panic("OOM");
+        }
```

## Tested
Not recorded.

## Details
- Raikoh invisible in dash attacks (discussion #18; R with B or Y, all backends and frame rates, game frames too): during the move the game draws him only into a 640x480 after-image target (`0x80D62000`), set with the back buffer's own Z surface (`0x10681C`), then CopyRects it to `0x80AD5000` and draws that over the screen twice (alpha blended, then added); a black quad at alpha 0x40 into the target (no Z) each frame fades the trail. On the Xbox the target draws against the scene's depth, cleared with the back buffer; ours had its own depth buffer that nothing cleared (zero), so every character draw failed the depth test and only his shadow and the sword trail (drawn on the back buffer) showed. SetRenderTarget now starts such a target's depth and stencil from a copy of the back buffer's (a `copy` op with `depth`: scaled blit, the whole wide view when 3D is widened). The depth he draws there does not go back to the back buffer. He shows as a faint dark ghost, as the game's alpha (about 0.8 on the body) and the fade give; not compared with Xbox footage.

## Open
- Still wrong there: back on the back buffer, the after-image is drawn twice through the stencil, EQUAL 1 and NOTEQUAL 1 (two FVF quads), i.e. masked by where Raikoh just drew. On the Xbox those 1s are in the shared Z surface; ours stay in the target's own buffer, so the back buffer reads 0: the EQUAL pass draws nothing and the NOTEQUAL pass draws everywhere. Likely why he is a faint ghost. Fixing it means the target and the back buffer sharing one depth-stencil buffer, i.e. the target at the back buffer's host size (853x480 times scale when widened) with the back buffer's viewport and edge rules; or replaying his draws into the back buffer's stencil with colour writes off. Not done; compare with Xbox footage first.