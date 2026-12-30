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
- Host: `src/gl_hle.zig` `bottom2d`: 2D that ends at the bottom of the screen (also in 4:3).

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
- With the scripted play tests (`tests/e2e/test_menu_animation.py`, a separate pull request): `test_title_ripple[16-9]` fails without the fix (a cut at column 746) and passes with it. All 41 scenarios pass.
- In the Heavens, Tower of Water and Forbidden Mansion in 16:9 (in play, and the pause menu of the last two) are the
  same to the last pixel as before, 50 pictures.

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

## The bottom row (2026-12-29)
Reported after the right-edge column: a thin line along the bottom of the picture (on a Steam Deck, just above
the lower black bar). Where it showed, in 16:9 and in 4:3 (`RECOMP_WIDESCREEN=0`):
- Menus with the patterned bands (Load, the "Next Stage" stage menu): the last guest row (2 host rows at `scale` 2)
  showed the layer beneath the lower band, an orange line on the Load screen. At every scale, 1 included.
- Title screen and main menu: the last host rows under the lower black border were bright (the picture's colours),
  and the title-to-menu ripple smeared them into blobs along the bottom. At scale 2 to 4, not at 1.
- Not in stages, and not in the game's own pause menu (its band already reached the edge).

Two causes, read from a draw log with the quads' y spans and texture coordinates:
- The game. The lower band's tiles (128 px wide, clamped, point filtered by the game) are drawn from y 352 to 479
  with v 1 to 0; the upper ones from 0 to 127 with v 0 to 1 (479 - y). D3D covers the pixel centres y0 <= y < y1,
  so row 479 is not covered. By those rules it is not covered on the Xbox either, where a TV's overscan hides it
  (not checked on hardware). At scale 1 the renderer samples exactly D3D's centres and left the same row.
- The renderer. Pre-transformed vertices are shifted by half a host pixel (`0.5 / scale`, `genVs`), so host row k
  samples guest y = k / scale: the first row is y 0 and the last is 480 - 1/scale (479.5 at scale 2, 479.75 at 4),
  below the last centre D3D samples (479). The title's lower border is a wrapping tile drawn from 416 to 480
  with v 0.99 to -0.01 (multiply blend): v is 0.0056 at y 479 but -0.0022 at 479.5, which wraps to the bright end
  of its gradient, so that row was not darkened. A quad drawn to 479.5 (the title has one) has its edge on that
  row's centre too; that case was not seen on its own.

`bottom2d` (called from `drawGl`): a pre-transformed quad drawn to the back buffer whose lowest edge is in the
last row or on the bottom edge (479 <= y <= 480) has those vertices moved to 481 - 1/scale. The band reaches the
edge, and the border's v at the last host row is 0.99 - 63.5 / 64.5 = 0.0055 at scale 2, what the guest's last row
samples. Texture coordinates stay, so such a quad's texture stretches by up to 1.75 px over its height. Draws that
sample a render target (a post effect's copy of the screen) are left alone, so a feedback effect cannot creep.

Commit `eee092a` (Fix the line along the bottom of the screen in menus and on the title):
```zig
+fn bottom2d(verts: [*]const u8, stride: u32, n: u32, xprim: u32) ?[]const u8 {
+    const group: u32 = if (xprim == 8) 4 else if (n <= 6) n else return null;
+    const to = 481 - 1 / @as(f32, @floatFromInt(scale));
+    var out: ?[]u8 = null;
+    var g: u32 = 0;
+    while (g + group <= n) : (g += group) {
+        var hi: f32 = -1e9;
+        for (g..g + group) |i| hi = @max(hi, std.mem.bytesToValue(f32, verts[i * stride + 4 ..][0..4]));
+        if (hi < 479 or hi > 480 or hi == to) continue;
+        if (out == null) {
+            row_buf.clearRetainingCapacity();
+            row_buf.appendSlice(alloc, verts[0 .. n * stride]) catch return null;
+            out = row_buf.items;
+        }
+        for (g..g + group) |i| {
+            const y: *align(1) f32 = @ptrCast(out.?[i * stride + 4 ..][0..4]);
+            if (y.* == hi) y.* = to;
+        }
+    }
+    return out;
+}
```
```zig
+        if (p.key.rhw != 0 and target_fbo == fbo and idx == null and for (d.tex) |t| {
+            if (t.rt) break false;
+        } else true) if (bottom2d(src, stride, n, xprim)) |b2| {
+            src = b2.ptr;
+        };
```

Tested on Windows (d3d11, RX 6700 XT) with `RECOMP_SHOT` window frames, the build before the fix against the build
after; mean R G B of whole window rows:

| Frame | Window, scale | Before | After |
|---|---|---|---|
| Load screen, last 2 rows | 1706x960 (1:1), 2 | 70.5 39.7 13.5 (orange), twice | 16.9 36.7 43.0, 18.1 38.3 44.5 (the band) |
| Load screen, last picture row (759) | 1280x800 client (Deck), 2 | 65.5 40.5 14.9 | 17.9 38.1 44.2 |
| Load screen, last row | 853x480 (1:1), 1 | 63.0 41.1 16.0 | 16.9 36.7 43.0 |
| Load screen, last 3 rows | 2560x1440 borderless, 3 and 4 | 67.8 40.0 14.3 | 16.9 36.7 43.0, the last 18.1 38.3 44.4 (17.9 38.0 44.2 at 4) |
| Load screen, last 2 rows | 1280x960, 2, 4:3 | 67.7 40.0 14.0 | 16.8 36.6 42.9, 18.1 38.3 44.4 |
| Title, last 3 rows, R only | 1706x960, 2 | 10.8, 43.9, 115.0 | 0.0 (the border) |
| Main menu, last 2 rows, R only | 1706x960, 2 | 118.8, 124.4 | 118.3, 118.8 |
| Main menu, last 2 rows, R only | 853x480, 1 | 117.6, 118.8 | the same |

At every size above the main menu's top 3 rows are the same before and after (difference 0.00) and its first and
last 3 columns within 0.1 (a column's mean includes the changed bottom rows). A stage frame (m001, standing
still) is the same in its top and bottom rows, and the game's pause menu keeps its band (its last host row now
shows the guest's last row, 31.6 13.4 5.0, instead of the texel row after it, 29.7 11.6 4.1). Linux: WSL2, Mesa D3D12, scale 2, 1706x960: the same numbers before (65.4 40.4 14.9 on the Load screen) and
after. `zig build test` and `zig build setup` pass. Not tested: vulkan and gl backends, a real Steam Deck, the
SteamOS VM, cutscene letterbox bars, stages other than m001.

## Open
- The main menu's first window column is redder than the second in 16:9 (80.3 59.1 53.6 beside 58.1 60.2 60.4 at
  1706x960; one host column at scale 1 and 2; not in 4:3). Seen while measuring the bottom row, before and after
  that fix; not looked into.
- A flipped tile that wraps (v 0.99 to -0.01) and ends inside the screen would show the same bright last host
  row there: `bottom2d` only treats the screen's bottom edge. None was seen.
- Whether the Xbox shows row 479 of the menus uncovered is not checked on hardware.
- Pause menu overlay: a full-width overlay's clamped texture edge darkens the left pillar a little.
