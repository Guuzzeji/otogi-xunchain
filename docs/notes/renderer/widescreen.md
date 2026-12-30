# Widescreen (16:9, hor+): projection, 2D edge extension, movie

Area: renderer · Status: fixed · Issues: #9 (movie)
Stages: stage camera, title screen, pause menu, cutscene letterbox · Updated: 2026-12-29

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
  - The movie (issue #9) stays 4:3 with black sides: extending its full-screen draw of the movie target
    (X8R8G8B8, filled from the YUY2 frame) only smeared the clamped edge columns into streaks. A target a
    YUY2/UYVY texture was drawn into in the last 30 frames is the movie target (`isMovie`); a draw sampling it
    (or a YUY2 texture itself) skips the edge rules. The trailer is the only XMV on the disc; cutscenes are in-engine.
    Filling 16:9 would mean cropping a quarter of its height.
  - Known: in the pause menu a full-width overlay's clamped texture edge darkens the left pillar a little. Cutscene
    letterbox bars are handled by the full-width rule but were not seen in a test run.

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

## The right-edge column (2026-12-29)
A Steam Deck player saw a thin strip at the right edge of the stage-select screen where the tiled background
did not reach. Two causes:
- `extend2d`: `bbw()` is 853, so the pillars total 213 px, an odd number. `off` is 106 and both edges moved by
  106: the right edge landed on 746 of 853 and the last guest column (2 host columns at `scale` 2) kept the clear
  colour. The right edge now moves by `bbw() - 640 - off` (107). Banner tiles were not affected (they overshoot).
- `blitWindow` (16:9 windows only, not the Deck's 1280x800): it sized the picture from the buffer's 853:480, a
  third of a pixel short of 16:9, so a 2560x1440 window got a 2559 px picture and one black column at the right.
  It now uses the picture's aspect (`640 * wide() / 480`) and rounds.

Commit `0ae2097` (Fix the missing column at the right edge of the screen):
```zig
+    const off_r = @as(f32, @floatFromInt(bbw() - 640)) - off; // the pillars total an odd 213: the right one is a pixel wider
-            const d: f32 = if (x.* <= 0.5) -off else if (x.* >= 639) off else continue;
+            const d: f32 = if (x.* <= 0.5) -off else if (x.* >= 639) off_r else continue;
```
```zig
-    const w: i32 = @min(sz[0], @divTrunc(sz[1] * bw, 480));
-    const h: i32 = @divTrunc(w * 480, bw);
+    const aspect = 640.0 * wide() / 480.0;
+    const w: i32 = @min(sz[0], @as(i32, @intFromFloat(@round(@as(f32, @floatFromInt(sz[1])) * aspect))));
+    const h: i32 = @min(sz[1], @as(i32, @intFromFloat(@round(@as(f32, @floatFromInt(w)) / aspect))));
```

Tested on Windows, d3d11, scale 2, 2560x1440, with `RECOMP_SHOT` frames of the title, menus and m001: the last
window column was black (0) in every frame before; after, it matches its neighbours (title: 129.5 beside 129.3).
Not tested at 1280x800, where `w` is 1280 either way and only the `extend2d` half applies. The 4:3 middle is
still 106 px left and 107 px right (`bbSpan`).

## Open
- Pause menu overlay: a full-width overlay's clamped texture edge darkens the left pillar a little.
- Cutscene letterbox bars: not seen in a test run.
