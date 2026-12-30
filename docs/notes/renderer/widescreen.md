# Widescreen (16:9, hor+): projection, 2D edge extension, movie

Area: renderer · Status: fixed · Issues: #9 (movie)
Stages: stage camera, title screen, pause menu, cutscene letterbox · Updated: 2026-12-30

## Summary
Widescreen is on by default: the back buffer is 853x480 and 3D stretches across it in stages, while 2D edges are extended
rather than stretched. `RECOMP_WIDESCREEN=0` gives the original 4:3 image.

## Where
- Guest: `sub_000E983E` / `0xE983E`: `D3DXMatrixPerspectiveFovLH(out, fovy, aspect, zn, zf)`.
- Guest callers: title screen `0xD09BF` (left 4:3); stage camera `0x1B86B`, `0x428FE`, `0x83F48`, `0x846A3`; `0xD4048` (aspect 1, stays).
- Host: `src/manual.zig`: widens a 4:3 aspect by 4/3 and stamps `gl_hle.wide_frame`.
- Host: `src/gl_hle.zig` `wide()`: the factor (4/3 or 1 when `RECOMP_WIDESCREEN=0`); `wideNow`; `extend2d`; `uploadTscale`; `isMovie`; `addCopy`.

## Details
- Widescreen (hor+, 16:9, default on; `RECOMP_WIDESCREEN=0` gives the original 4:3 image):
  - `sub_000E983E` is `D3DXMatrixPerspectiveFovLH(out, fovy, aspect, zn, zf)`. `manual.zig` widens a 4:3 aspect by 4/3
    and stamps `gl_hle.wide_frame`. The title screen's caller (`0xD09BF`) is left alone: its 3D logo belongs to a 4:3
    composition. Other callers: stage camera `0x1B86B`, `0x428FE`, `0x83F48`, `0x846A3`; `0xD4048` (aspect 1) stays.
  - The back buffer is 853x480 (times scale). 3D stretches across it only while a widened projection is in use
    (`wideNow`, in stages); otherwise 3D and narrow 2D (HUD, text) keep their 4:3 place in the middle.
  - 2D touching a screen edge (backgrounds, banners, tiled pictures, fades, letterbox bars, the SEGA white screen) is extended,
    not stretched (`extend2d`): its edge vertices move out to the buffer's edges with texture coordinates extrapolated,
    so tiled patterns carry on and a picture inside a full-screen layer (the title logo) keeps its shape. A
    picture with faded edges (the stage menu's bamboo preview) stays 4:3 with the pattern beneath it at the sides.
    Banner tiles (edge quads 16-256 px wide, a power of two; the menus draw their bands as 128 px tiles with clamped
    textures) repeat outward instead, as extrapolating a clamped tile only smears its edge texels.
  - A full-width `CopyRects` of the back buffer squeezes the whole wide buffer into its 640 columns. A full-width draw
    of such a copy (pause blur, menu desaturate) stretches back; a draw kept in the middle (the title logo's
    refraction) samples it remapped to its 4:3 position (`uploadTscale`, `u_tscale.zw` offset).
  - The title's ripples (Start, New Game, Load Game; drawn from `0x156DC`, see `../game-runtime/title-ripple.md`) also draw
    a copy, on a quad that grows 18.2 px a tick on each side, past the screen: at New Game x is 499..536, then
    280..754, -10..1045, -338..1373. It keeps its 4:3 place and size and shows past the 4:3 picture's edges. Before,
    it was clipped to the 4:3 viewport (columns 106-745) as long as only its right edge was past the screen, and once
    the left one was too, the full-width rule stretched it, so it jumped. What tells it from a full-width copy is the
    left edge: a copy laid on the screen starts at exactly x 0. All copy draws of all 29 levels (20 s and the pause
    menu of each) do, or are 32 px tiles within the screen; only the ripples start elsewhere.
  - The movie (issue #9) stays 4:3 with black sides: extending its full-screen draw of the movie target
    (X8R8G8B8, filled from the YUY2 frame) only smeared the clamped edge columns into streaks. A target a
    YUY2/UYVY texture was drawn into in the last 30 frames is the movie target (`isMovie`); a draw sampling it
    (or a YUY2 texture itself) skips the edge rules. The trailer is the only XMV on the disc; cutscenes are in-engine.
    Filling 16:9 would mean cropping a quarter of its height.
  - Known: in the pause menu a full-width overlay's clamped texture edge darkens the left pillar a little. Cutscene
    letterbox bars are handled by the full-width rule (seen in In the Heavens' opening, 2026-12-30).

## Fix
Introduced in commit `f34f330` (M5: 16:9 widescreen (hor+)):
```zig
/// Widescreen (hor+) widens the back buffer to 16:9 by this factor;
/// RECOMP_WIDESCREEN=0 keeps 4:3. 3D stretches across it (manual.zig widens
/// the projection's aspect to match) and pre-transformed 2D stays 4:3 in the middle.
pub fn wide() f32 {
    const S = struct {
        var v: f32 = 0;
    };
    if (S.v == 0) S.v = if (std.c.getenv("RECOMP_WIDESCREEN")) |e| (if (e[0] == '0') 1 else 4.0 / 3.0) else 4.0 / 3.0;
    return S.v;
}
```
Movie kept 4:3, commit `d12b13d` (Keep the title trailer 4:3 with black sides in widescreen):
```zig
fn isMovie(data: u32, xfmt: u32) bool {
    return isYuv(xfmt) or (data == movie_rt and gframe -% movie_frame <= 30);
}
```
Pause-blur and "In the Heavens" targets that hold the whole wide view, commit `ba3df6f` (Fix In the Heavens white-out and Tower of Water's waterfall):
```zig
-    if (target_fbo != fbo) for (stage_tex) |t| if (isCopy(t)) addCopy(d3d.resData(render_target));
+    } else false)) addCopy(d3d.resData(render_target));
```

Title ripples not cut off or stretched (Keep the title's ripple whole in widescreen):
```zig
+        // A copy not laid on the screen from its left edge (the title's growing ripple) keeps
+        // its 4:3 place and size, but is not cut off at the 4:3 picture's edges.
-            const copy = for (d.tex) |t| {
-                if (t.copy or (xs[0] <= 0.5 and xs[1] >= 639 and t.still)) break true;
-            } else false;
-            const ext = if (!copy and idx == null and vp.x == 0 and vp.w == 640) extend2d(src, stride, n, xprim) else null;
-            if (logging) std.debug.print("       edge: copy={} ext={}\n", .{ copy, ext != null });
+            var copy = false;
+            var still = false;
+            for (d.tex) |t| {
+                copy = copy or t.copy;
+                still = still or (xs[0] <= 0.5 and xs[1] >= 639 and t.still);
+            }
+            const ext = if (idx != null or vp.x != 0 or vp.w != 640) null else if (copy and @abs(xs[0]) > 0.5) src[0..bytes] else if (copy or still) null else extend2d(src, stride, n, xprim);
+            if (logging) std.debug.print("       edge: copy={} still={} ext={}\n", .{ copy, still, ext != null });
```

## Tested
2026-12-30, Windows, d3d11, 853x480, the title ripples; in WSL2 the scenarios pass too:
- New Game: the step at column 745/746 was up to 35 (ticks 595-613), now 8 or less. Load Game: 37 before, nothing
  at that column now. The Start ripple no longer jumps at tick 419. 640x480 is the same to the last pixel (48 ticks of New Game, 60 of Start).
- `test_title_ripple[16-9]` fails without the fix (a cut at column 746) and passes with it. All 41 scenarios pass.
- In the Heavens, Tower of Water and Forbidden Mansion in 16:9 (in play, and the pause menu of the last two) are the
  same to the last pixel as before, 50 pictures.

## Open
- The two rightmost columns (851, 852) of extended 2D are wrong: dark at the title, a pink line through
  the letterbox bars of In the Heavens' opening. Not the ripple: `extend2d` moves both edges out by `(853 - 640) / 2` = 106, so the right one
  ends at 852 of 853. Moving the right edge by 107 (`bbw() - 640 - off`) cleared both in a trial build, at the title
  and in In the Heavens; not done, as it touches all 2D.
- Pause menu overlay: a full-width overlay's clamped texture edge darkens the left pillar a little.
