# Frame rate: Swap paced to 30 Hz on a vblank grid

Area: core-game · Status: fixed · Issues: #2 · Stages: none (milestone M4) · Updated: 2026-12-21

## Summary
The game steps once per frame and asks for every second vblank, so Swap is held to 30 Hz. Holding 60 ran the game at twice its speed. The 60 Hz line under Details is the older pacing; the 30 Hz bullet supersedes it.

## Where
- Guest: `CreateDevice` `0x159D0` (asks for `FullScreen_PresentationInterval` `0x80000002`).
- Host: `src/gl_hle.zig` (Swap pacing, `present_period`).
- Settings / env: `RECOMP_FPS=1` prints presents per second every 5 s.

## Fix
Commit `227377a` (M4: 30 fps pacing, bump mapping, render-target depth, ack-thread CPU):
```zig
/// Otogi's CreateDevice (0x159D0) asks for FullScreen_PresentationInterval
/// 0x80000002: every second vblank of 60 Hz, at once when late. Its game
/// logic steps once per frame, so 30 Hz is its speed.
const present_period = 1000.0 / 30.0;
```

## Details
- Frame rate: CreateDevice (`0x159D0`) asks for `FullScreen_PresentationInterval` 0x80000002 (every second vblank,
  at once when late) and the game steps once per frame, so Swap is held to 30 Hz on a vblank grid. Holding 60 ran
  the game at twice its speed. `zig build` defaults to `-Doptimize=fast`: the Debug renderer could not keep up.
  `RECOMP_FPS=1` prints presents per second every 5 s.
- Swap is held to 60 Hz: nothing else paces it, and the title otherwise runs ~1000 fps.
