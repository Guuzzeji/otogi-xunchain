# Performance: map where the game is slow, and compare two builds

Area: toolchain · Status: reference · Issues: #41 (used as the check)
Stages: all 29 · Updated: 2026-12-30

## Summary
`frame_log = 1` writes a line per game frame: what it cost and where the player and camera were. `tests/e2e/perf.py`
makes maps of it, plays every level for one by itself, and compares two builds on fixed moments. All on one PC:
numbers of two PCs do not compare.

## Where
- Host: `src/gl_hle.zig` `frameLog` (render thread, before `frameStats`): `logs/frames.csv`. Settings / env: `frame_log`,
  `RECOMP_FRAME_LOG`. Off, it costs one test a frame.
- Scripts: `tests/e2e/perf.py` (`tour`, `map`, `bench`, `pick`), `tests/e2e/bench.json` (the fixed moments),
  `tests/e2e/test_perf.py`.

## Use
```sh
.venv/Scripts/python tests/e2e/perf.py map logs/frames.csv   # your own play, with frame_log = 1 -> logs/e2e/perf/played.html
.venv/Scripts/python tests/e2e/perf.py tour                  # 29 levels, 20 s each, 2.5 minutes -> logs/e2e/perf/report.html
zig build -p logs/e2e/build-before                           # on the old commit
.venv/Scripts/python tests/e2e/perf.py bench --against logs/e2e/build-before   # 1.5 minutes; exit code 1 if slower
```
`tour` and `bench` play at `scale = 2`, what players start with (`--set scale=1 gfx=vulkan` for others).

## Details
- `frames.csv`: `frame,level,x,y,z,eye_x,eye_y,eye_z,yaw,game_ms,render_ms,total_ms,longest_gap_ms,shown,draws,uploads`.
  `level` is the number in `LEVELS` (`tests/e2e/otogi.py`), -1 outside one; `perf.py` shows names. `game_ms`: the game
  thread between two Swaps. `render_ms`: the drawing thread's work for that frame, all in-between pictures too.
  `longest_gap_ms`: the longest time between two shown pictures.
- A frame's cost is the larger of `game_ms` and `render_ms`: the threads run side by side, and there are 33 ms.
  What the graphics card itself takes is not in it, only what drawing takes on the processor.
- The map's squares are 2,000 wide, seen from above, coloured by the worst 1 % of the frames there. The worst moments
  go by the median of 5 frames, so a hiccup of the PC is not one.
- Games are made ready six at a time and measured one by one, the others standing still.
- A benchmark is 90 ticks from a set of inputs, the same game every time. Three runs of each build, taking turns; the
  median of the three for each tick, then the typical (median) and the worst 1 % (here one frame).
- The worst frame varies by 12 % between runs of one build, the typical one by 3 %. So "slower" is 10 % and 0.3 ms for the
  typical, 25 % and 1 ms for the worst.
- `pick` takes the last tour's six worst levels into `bench.json`. Moments with written out inputs stay: the dash
  attack is one, as none of the six had one and they missed issue #41.

## Tested
2026-12-30, Windows 11, Core i5-12600K, Radeon RX 6700 XT, d3d11, scale 2, 16:9, 30 fps, nothing else running:
- A build against itself: 0 of 6 slower. The build without the fix for #41 (depth and stencil copied together): the dash
  attack 7.6 ms typical against 1.7, "SLOWER"; the other six the same.
- Tour, the worst 1 % of 600 frames from each level's start, in ms: Eternal Night 12.0, Darkfire Cave 11.2, Ancient
  Capital 11.1, Mountain Gates 9.7, A Clouded Moon 9.6, Ethereal Palace 9.3, Lair of Fire 9.1; the lowest Sealed Palace 2.1.
  Typical frames 1.5 to 4.4. Nothing comes near 33.

## Open
- Ancient Capital, 111 to 200 ticks after `take_control` with inputs 7: tick 1560 takes 19 to 20 ms to draw in every run,
  8 on the ticks beside it, with no texture upload. Not traced.
- The tour sees 20 s from each level's start. Your own `frames.csv` is the way to the rest.
- Not measured on Linux, on the Steam Deck, or in time the graphics card takes.
