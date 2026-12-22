# Render thread read-backs (CopyRects and Lock2DSurface waiting on the GPU)

Area: game-runtime · Status: fixed · Issues: #2
Stages: post effects (pause blur) · Updated: 2026-12-21

## Summary
A partial CopyRects or a Lock of a surface a whole-surface copy left on the GPU has to wait for the render thread to draw the frame so far. The post effects' full-screen copies were 18 of the game thread's 23 ms until they became GPU blits.

## Symptom
Game thread time was dominated by read-backs for the post effects' full-screen copies.

## Where
- Host: `src/gl_hle.zig` `serveSync`: waits while the render thread draws what the game's frame has recorded so far on top of the frame before, then reads the pixels.
- Host: `src/gl_hle.zig` `Lock2DSurface` (hooked): locking a surface a whole-surface copy left on the GPU.

## Cause
A CopyRects into part of a surface, or a Lock of such a surface, needs the pixels now, so the game thread waits for the render thread.

## Fix
Commit `5e94eea` (Cut draw cost and draw on a second thread (issue #2) (#6)): the read-back path (`serveSync`) and the GPU-blit replacement for the post effects' copies are in this commit; no separate commit for the blit change was found.
```zig
fn serveSync() void {
...
        serveSync();
...
            if (idle) pumpMessages() else serveSync();
```

## Tested
Not recorded here; the pause menu (which blurs through render targets) was tested (see `render-thread.md`).

## Details
- Read-backs: a CopyRects into part of a surface, or the game locking (`Lock2DSurface`, hooked) a surface a whole-surface copy left on the GPU, waits while the render thread draws what the game's frame has recorded so far on top of the frame before, and reads the pixels (`serveSync`). The post effects' two full-screen copies a frame did this at first: 18 of the game thread's 23 ms. They are GPU blits now (and filtered, at the render scale, where the read-back sampled nearest down to 640x480).

## Open
None recorded.
