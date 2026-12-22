# Render thread: the game thread records, a second thread draws

Area: game-runtime · Status: fixed · Issues: #2
Stages: all · Updated: 2026-12-21

## Summary
The game thread calls no GL. It records each frame's draws and copies, and a render thread draws them, one game frame of latency behind. This is the 30 Hz pacing.

## Symptom
Render time and game time were on one thread (single thread: 110-113 shown at 120 Hz on m001's opening, scale 2).

## Where
- Host: `src/gl_hle.zig` "Mesh cache", "Merged draws", texture and program tables: the render thread's state, read from the game thread's recorded frames.
- Host: `src/gl_hle.zig` `serveSync`: read-backs.
- Host: `src/gl_hle.zig` `Frame`: three frames go round.
- Host: `src/manual.zig` and the window code in `src/gl_hle.zig`: the render thread's own Win32 window.

## Cause
Not applicable (design note). The game thread's draw recording and ANGLE's draw call were one thread's cost.

## Fix
Commit `5e94eea` (Cut draw cost and draw on a second thread (issue #2) (#6)):
```zig
+/// The render thread, started on first use; false when it could not get a context.
```

## Tested
m001's opening at 2,300-2,500 draws, 120 Hz, scale 2: game thread 3.5 ms a frame (1.4 recording), render thread 17-18 ms over the four passes, 119.8-120 shown (single thread: 110-113).

## Details
- Render thread: the game thread calls no GL. `draw`, Clear and whole-surface CopyRects are recorded into a frame (what interpolation recorded already, plus the bytes of textures whose hash changed and new render targets); Swap hands it over and waits until the render thread has shown the frame before, which is the 30 Hz pacing. The render thread draws the in-between passes and the frame itself in its slot. Three frames go round: one being built, the one being drawn and the one before it to blend from.
  - Shaders are kept by content, handle -> table index looked up when the draw is recorded, so a handle reused for another shader (heap reclaim) does not change draws already recorded. Tables are fixed-size (1024) so the render thread can read them while the game thread appends.
  - Costs: one more game frame of latency (the hand-over). The debug menu and cheats run on the render thread and write guest memory from there.
- Read-backs: see `render-thread-readbacks.md`.

## Open
- Not tested: the game-over still (the Lock path); the pause menu, which blurs through render targets, is.
