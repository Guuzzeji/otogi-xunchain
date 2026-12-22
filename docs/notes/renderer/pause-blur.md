# Pause menu blur (back buffer copy, downsample, draw back)

Area: renderer · Status: fixed · Issues: none
Stages: pause menu (start button in stage) · Updated: 2026-12-21

## Summary
The pause blur copies the back buffer, downsamples it to 320x240 and draws that back. A target built from a back buffer copy is
tracked so the blur stretches across the wide view instead of extending its edge.

## Where
- Host: `src/gl_hle.zig` `addCopy(data)`: remembers each back buffer copy target (`bb_copies`).
- Host: `src/gl_hle.zig` `CopyRects` path: the copy the blur reads from.

## Details
- Pause blur: it copies the back buffer, downsamples the copy into a 320x240 target and draws that back. A target drawn
  from a back buffer copy counts as one (`addCopy`), so the blur stretches across instead of extending its edge.

## Fix
Commit `39f66b5` (M5: pause blur fix, frame interpolation) added `addCopy`:
```zig
fn addCopy(data: u32) void {
    if (std.mem.indexOfScalar(u32, &bb_copies, data) != null) return;
    bb_copies[bb_copy_next] = data;
    bb_copy_next = (bb_copy_next + 1) % bb_copies.len;
}
```
Commit `ba3df6f` (Fix In the Heavens white-out and Tower of Water's waterfall) widened the rule to copies of wide targets, see `widescreen.md`.
