# Interpolation judder, 30-shown stall and flicker probe

Area: renderer · Status: fixed · Issues: #1, #15
Stages: stage 1 · Updated: 2026-11-01

## Summary
In-betweens were showing late or on a 30 Hz grid, and one slow pass could pin the shown rate at 30 until restart. Each in-between
now blends for the time it is shown at, the render thread schedules them, and `pacer.zig` keeps the cost average honest.

## Where
- Host: `src/gl_hle.zig` `renderThread`: schedules in-between frames; `fr_pass_ms` decides the spacing.
- Host: `src/pacer.zig` `cost()`: running cost of one in-between, capped per game frame.
- Log: `[GL] in-between frames on|off: one costs N ms` (printed when they switch).

## Details
- Judder report (issue #1, 120 shown on an ultrawide, vsync off): in-betweens were due on an even grid of
  `30 * n` frames a second and blended for their place on it, but Swap only starts after the game's work, so the
  first one showed late (or not at all) with the picture for an earlier time; and a 144 Hz monitor got 120.
  Now each in-between is blended for the time it is shown at (`swapInterp`), at the monitor's own rate.
  Nothing can show while the game thread does its own work, so in-betweens show every second (third...) refresh
  when the work plus one replay takes longer than one: fewer frames, evenly spaced. Measured on the dev machine
  (RX 6700 XT, vsync off, `framerate = 120`, stage 1): work 22 ms, one replay 8 ms (1,440 draws). Before: 56 shown
  a second with 40 ms gaps (an in-between at 30 ms into the slot, the real frame 3 ms later). After: 30 shown,
  34 ms gaps, as nothing fits; menus (work 7 ms) show 60. `RECOMP_FPS=1` prints the longest gap and the work time.
  More frames in a stage need less work a frame, or the replays on a second thread while the game runs.
  With the render thread (below) it is that thread that schedules them (`renderThread`), and what one in-between
  costs to draw (`fr_pass_ms`), not the game's work, decides the spacing: the same opening shows 137 of 144.
- Stuck at 30 shown (issues #15, #1): `fr_pass_ms` was measured only inside the loop it gates. One slow pass
  (about 200 ms: a program compiling as the pause menu opens) lifted the average past what fits between two game
  frames, the loop stopped, and nothing lowered the average again until a restart. Now a sample counts as one game
  frame at most and the average falls while no in-between runs (`pacer.zig`); the log says when they go off and on.
  Forcing the average to 30 ms brings them back within five game frames.
- Flicker report (2026-11-01): a probe reading nine points of the window after every shown frame (title, menus,
  stage, combat, 95 s at 120 Hz, vsync off) found no black frames except the game's own cut at stage start.
  Unexplained; vsync was added in case it was tearing.

## Fix
Stall fix, commit `c1e13f1` (Fix the game staying at 30 shown frames after one slow frame):
```zig
const pacer = @import("pacer.zig");
var fr_slow = false; // an in-between costs too much to fit one
var fr_said: u32 = 0;
-                fr_pass_ms += (nowMs() - t0 - fr_pass_ms) * 0.1;
+                fr_pass_ms = pacer.cost(fr_pass_ms, nowMs() - t0, present_period);
+            // For reports of a game stuck at 30 shown frames (issue #15).
+            const slow = slot * 1.5 >= present_period;
+            if (slow != fr_slow and fr_said < 20) {
+                fr_said += 1;
+                std.debug.print("[GL] in-between frames {s}: one costs {d:.1} ms\n", .{ if (slow) "off" else "on", fr_pass_ms });
+            }
```
Judder fix: the PR branch `fix/frame-blend-judder` merged as commit `9c5d48e` (Merge pull request #4 from Guuzzeji/fix/frame-blend-judder); the per-slot blend change is in `5e94eea`. No separate snippet pasted.

## Open
- Flicker probe: the cause of the flicker report is unexplained.
