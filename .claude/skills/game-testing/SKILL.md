---
name: game-testing
description: Play and check the game by script or by hand through the otogi MCP tools - enter any level, step tick by tick, take screenshots and strips of an animation, read health and position, replay to a moment, save a scenario - and run the scenarios on Windows and Linux. Use after any change to the game host, renderer, input, cheats or the lifted code, to reproduce or narrow down a gameplay, graphics or animation bug, and to write a regression test.
---

# Testing the game by playing it

The game runs hidden and silent, one tick (1/30 s) at a time, from the player's own disc files. The same start
and the same inputs give the same game, on Windows and Linux. `docs/notes/toolchain/test-harness.md` says how.
Call levels by their names (Forbidden Mansion), never by number.

## Pick the way in

| Want | Use |
|---|---|
| Did my change break play? | `python tests/e2e/run.py` (builds, all scenarios, Windows and WSL; `--only windows`, `-k pause`) |
| Does a level still load, play and repeat? | `python tests/e2e/levels.py --level "Red Sea"` (none: all 29) |
| Does anything in view go missing at the edges? | `python tests/e2e/sweep.py --level "Red Sea"` (none: all 29; `--set fov=1.4`) |
| Is a change slower? | `python tests/e2e/perf.py bench --against logs/e2e/build-before` (1.5 minutes, nothing else running) |
| Where is the game slow? | `python tests/e2e/perf.py tour`, or `map logs/frames.csv` of a play with `frame_log = 1` |
| Is a recording silent, or noise? | `python tests/e2e/sound.py <audio.wav>`; in the tools, `start(wav=True)` and `heard()` |
| Look at a bug, or find one | the `otogi` MCP tools, below |
| Someone to do that apart | the `game-tester` agent: give it the symptom, the level, and the build |

Python is `.venv/Scripts/python` (Linux: `.venv/bin/python`, and set `OTOGI_PYTHON` to it for the MCP server).
Build first, or you test the old game: `zig build -p logs/e2e/build`. After a change to `seeds/manual.h`, re-lift
before that. `levels.py` and pytest alone need `OTOGI_EXE=logs/e2e/build/bin/otogi.exe`.

## The tools

1. `start(level=...)` returns with the player standing in the level, able to move. `pictures=False` is fastest when
   only numbers matter. No `level`: the title, for menus. `settings` takes names from `settings.ini`.
2. `step("30 lup+a, 4 b, 60")` plays. `run_until("hp < 1000", held="lup")` plays until something is so.
3. Look: `screenshot()` for detail, `record(...)` for movement. `every=10` covers a long span cheaply; then go
   back and take the few ticks that matter with `per_tick=4`.
4. `replay(to_tick)` goes back to just before a moment. Halve the span until you have the first bad tick.
5. Menus. The game's own: `state` says the `screen`, the `item` the cursor is on and the `question` asked, and
   `run_until("item == Equip", held=...)` waits for them. Ours (F10, F1): `key("f10")`, `click("Settings")`,
   `own_menus()` for every control's box, `own_menus_picture()` to see it. F10 holds the game: close it before `step`.
6. Set a scene up instead of walking there: `place` the player, `enemies()` and `set_enemy(...)` to move, hold, weaken
   or kill one. `freeze(True)`, then `camera(at=player, yaw=..., pitch=15, away=4000)` and `screenshot()` looks at a
   moment from any side; `left_out()` says whether something in that view is not drawn. `freeze(False)` goes on.
7. `save_scenario(...)` turns the session into `tests/e2e/test_<name>.py`.

## Reading what comes back

- **Strips.** Green `812` is tick 812 as the game drew it; red `812.3` is a picture our renderer blended between
  ticks. Wrong only in red: our interpolation. Wrong in green too: the drawing or the game. Things that change once
  a tick while the rest glides are not interpolated.
- **Hashes.** `state` gives a hash of all the game's variables. Two runs with equal hashes at a tick are the same
  game there, so a difference on screen is in the drawing. Compare builds or settings that way: the same steps with
  `texture_filter` changed, or with `build="logs/e2e/build-before"` (`zig build -p` that folder from the old commit).
  Not `widescreen` or `fov`: enemies are only made out of view, so another view gives another game.
  A different hash after a change to the game's code or memory is not a bug by itself.
- **"The game is gone ... stuck".** A wait inside one tick never ended. The note says how such waits are handled;
  first check whether the normal game does it too.
- **`scene: true`.** A cutscene plays and the player has no control: tap Start (`4 start, 26`) until it is false.
- **Early death.** Enemies attack a player who stands still (A Chilled Moon's boss kills in 3 s), and health refills
  slowly by itself.
- **"not as approved".** A menu transition differs from the run kept in `logs/e2e/approved` (this PC only, made by the
  first run). Compare its `.png` with the `.now.png` beside it. If the new look is meant, run with `OTOGI_APPROVE=1`.
- **"known bugs"** in `run.py`'s last line are tests marked `xfail`: open bugs. Once fixed they fail: take the mark off.
- `metrics` is one frame's cost on this PC: compare it only with other runs on this PC with nothing else running. To
  say something is slower, use `perf.py bench`.
- **Only in real time?** Sound that breaks up, frame rates that do not come back: `Game(real=True)` in Python plays on the
  PC's clock (`tests/e2e/test_interruptions.py`). Such runs do not repeat.

## A scenario worth keeping

- Short: replay to just before the moment if you wandered, then only the steps needed.
- Checks say how it should be, in the game's own values (`hp`, `x`, `action`, a memory address), so for an open bug
  it fails now and passes once fixed. `save_scenario` says which it does.
- A test of a fix must fail with the fix taken out. Try it.
- `save_scenario`'s checks cannot see pictures. For a drawing bug write Python with `tests/e2e/animation.py` (frozen,
  uneven, not as approved), as `test_menu_animation.py` does, or keep the strip and the steps.
- Longer logic: write Python like `tests/e2e/test_basics.py`; menus: `tests/e2e/menus.py`.

Linux, WSL and the SteamOS VM: the `vm-testing` skill. Menus' looks: `ux-review`.
