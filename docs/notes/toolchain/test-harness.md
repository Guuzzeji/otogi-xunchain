# Test harness: play the game from a script, the same way every time

Area: toolchain · Status: reference · Issues: none
Stages: all 29 · Updated: 2026-12-30

## Summary
With `RECOMP_HARNESS=<port>` the game is stepped tick by tick by a Python script, hidden and silent, and two runs
with the same inputs and seed give the same game state after every tick. Everything runs on your own PC from your
own disc files; nothing of it is in CI, which has no disc.

## Where
- Host: `src/harness.zig`: the connection, the clock, the sound thread's turn. `src/manual.zig`: the guest waits
  it takes over. `gl_hle.zig` Swap calls `harness.tick()`.
- Toolkit: `g_xbox_virtual_ns` (`kernel_hal.c`), `xbox_HarnessTimers` (`kernel_bridge.c`), `xbox_ReserveThreadTibs`
  (`xbox_memory_layout.c`), `mcpx_apu_catch_up` (`apu_core.c`). All do nothing while the clock is 0.
- Scripts: `tests/e2e/otogi.py` (client, standard library only), `tests/e2e/repeat.py` (do runs match?),
  `tests/e2e/levels.py` (does each level open, play and repeat?), `tests/e2e/test_basics.py` (the scenarios, pytest),
  `tests/e2e/run.py` (build and run them on Windows and in WSL), `tests/e2e/session.py` (a play session that is kept,
  replayed and saved as a test), `tests/e2e/mcp_server.py` (the same for an agent; `.mcp.json` starts it),
  `tests/e2e/test_session.py`; menus: `menus.py`, `animation.py`, `test_menus.py`, `test_our_menus.py`,
  `test_menu_animation.py` (same folder); placing things: `world.py`, `sweep.py`, `test_world.py`; sound: `sound.py`,
  `test_sound.py`; `test_interruptions.py`, `test_past_bugs.py`; speed: `performance-tests.md`. How to use it all: `.claude/skills/game-testing/SKILL.md`; the agent:
  `.claude/agents/game-tester.md`.
- Env: `RECOMP_HARNESS`, `RECOMP_HARNESS_SHOW=1` (show the window), `RECOMP_HARNESS_BLIND=1` (no window, nothing
  drawn), `RECOMP_HARNESS_SIZE=1280x800` (the window), `RECOMP_HARNESS_REAL=1` (the PC's clock, below),
  `RECOMP_AUDIO_MUTE=1` (XAudio2 at its pace, unheard), `OTOGI_EXE` (which build the client runs), `OTOGI_APPROVE=1`
  (take today's menu animations as the approved ones).

## Use
```sh
.venv/Scripts/python tests/e2e/run.py              # all scenarios, Windows and Linux; --only windows, -k pause
zig build -p logs/e2e/build
OTOGI_EXE=logs/e2e/build/bin/otogi.exe .venv/Scripts/python tests/e2e/repeat.py --jobs 6
OTOGI_EXE=logs/e2e/build/bin/otogi.exe .venv/Scripts/python tests/e2e/levels.py --level "Red Sea" "Sea of Fire"
```
```python
from otogi import *
with Game("mine", wav=True) as g:      # logs/e2e/mine: log, saves of its own, audio.wav
    enter_level(g, "Forbidden Mansion")  # New Game, hub, the level; returns on its first live tick
    g.step(30, "lup+a")                # 30 ticks with the stick up and A held
    print(g.f32(HP), g.f32(EYE[0]))
```
More of the client:
- `Game(pictures=False)` draws nothing: for gameplay checks. `Game(show=True, speed=1)` is for watching.
- `speed(1/4)` is slow motion, `speed(0)` as fast as it runs. Only the wait after a frame changes: the game thread
  computes the same ticks.
- `record(ticks, held, per_tick=6, every=1)` then `strip(files, "x.png")`: up to 8 pictures a tick on one sheet. Green
  `812` is the tick as the game drew it; red `812.3` is blended from the tick before by `frameReplay`, as the frames
  above 30 fps are, so a fault only in red ones is in our interpolation. `screenshot("x.png")` is one tick.
- `run_until(lambda g: ..., ticks)`, `state()`, `position(g)`, `metrics()` (cost of the last frame on this PC).
- `take_control(g)` after `enter_level`: skips the opening shots and returns once the player obeys the stick.

`logs/e2e/<name>/game` is a link to `game/`; saves go to `logs/e2e/<name>/home`, never to the player's.

Levels go by the names the game's stage menu shows; `LEVELS` in `otogi.py` maps the 29 of them, in story order, to
their ids (`map/mNNN`). They come from `menu/message/us/name/stage.msg`: records of id, name and text offsets.

## MCP server
An agent plays one game at a time through `start`, `step`, `run_until`, `state`, `screenshot`, `record`, `clip`, `metrics`,
`speed`, `read_memory`, `write_memory`, `place`, `enemies`, `set_enemy`, `freeze`, `camera`, `left_out`, `replay`,
`save_scenario`, `stop` and those for menus. It is a thin layer over `Session`, which
keeps every step: `replay(tick)` starts over and plays them again, `save_scenario` writes them as a pytest file.
- Python packages `mcp` (2.4.1) and `pytest` go in `.venv`; the rest is the standard library. `.mcp.json` runs
  `.venv/Scripts/python.exe`, or `OTOGI_PYTHON` where that is not the path (Linux).
- Each server plays in `logs/e2e/mcp-<its process id>`: `otogi.log`, pictures, `audio.wav`. `tests/e2e/clean.py --delete` removes runs over a
  day old, unlinking their `game` first; `Partition*.img` in them are sparse, 5 GB in name only.
- The game's output goes to its log only: on the server's stdout it would break the protocol.
- `clip` plays inputs into an MP4 for a pull request (`Session.clip`, H.264 through `ffmpeg` on PATH, no sound): a second
  of pictures at a time, at the tick rate (`per_tick=2`: twice it, with our blended pictures), 30 s at most, bit rate capped
  to stay under GitHub's 10 MB. It returns stills taken from the finished video. Without `ffmpeg` it says so.
- `build` picks another build, to compare a fix with the version before it.

## Details: what makes runs repeat
The game steps once per Swap. The harness acts at the end of Swap on the game thread, and what used to follow the
PC's clock follows the tick count instead. Each of these made runs differ until it was handled:

- **Clocks.** TSC, performance counter, system time and `KeTickCount` come from `g_xbox_virtual_ns`, 1/30 s a tick.
  The guest reads `KeTickCount` in place (`0x14D0020`); a host thread refreshed it every ms, so it differed from
  the first tick. The harness writes it with each clock move.
- **Vblank, DPCs, kernel timers.** The toolkit's timer thread ran them on PC time. After boot
  `xbox_HarnessTimers` runs them on the guest thread that moved the clock, twice a tick (60 Hz). Without vblanks
  the menu stays on "Now Saving...".
- **Vblanks lost to a host thread.** The D3D interrupt routine and its DPC read the vblank's bit in `PMC_INTR_0`; the
  toolkit's `nv2a-ack` thread clears that bit every ms of PC time, and a pass that came first took the vblank away.
  9 of 80 boots lost one (D3D's count, `0x106B98`, rose by 1 in a tick and not by 2). The menus step only when two
  have passed (`sub_000C4F80`), so a loss on the wrong tick kept the title up a frame longer: about 1 boot in 50, in
  any level, and 44 words of menu state then differed for good (first seen in In the Heavens: pages `0x1D1000`,
  `0x2F0000`, `0x1386000`). A harness's vblanks now use the ack handshake the toolkit has for its 60 Hz schedule
  (`kernel_vblank_tick`, `xbox_VblankAckHeld` in `kernel_bridge.c`): 100 of 100 boots lose none.
- **The sound chip.** The APU thread renders the periods due by the clock and the harness waits until it is idle,
  interrupts and their DPCs included.
- **The sound streamer** (`sub_00072DA0`, the game's only other thread, object `0x602E20`) slept 33 ms between
  passes; now it runs one pass a tick while the game thread waits.
- **Waits inside a tick.** With the clock standing still these loops never end, so each poll moves time on:
  `sub_00072E60` (polled at `0x78037`) and `sub_00072A50` wait for the streamer; `sub_000728C0` (from `0x731DA`),
  `sub_0006EDF0` (from `0x6EEA0`, `0x6EEF0`, `0x6EF50`) and DirectSound's `sub_0012D13B` (from `0x12DC1F`) wait
  for a voice to stop. A tick over 5 s prints `[HARNESS] the game thread is stuck:` and the return addresses on its
  stack, innermost first (some are stale); the loop is in one of those functions.
- **Leaving the pause menu** the game loops at `0xC87D0` (in `sub_000C85A0`) until the button is let go, reading the
  pad (`sub_0002FB90`) with no Swap. A scripted button held for the whole step never was, so that read lets go of the
  pad (`src/manual.zig`). It is the only pad loop in the game without a Swap. Players always let go. The pad stays
  let go until the script asks for other buttons, so one step of 6 ticks and six of 1 play the same.
- **Heap.** The toolkit's helper threads took 288 bytes each from the guest heap whenever they started, which
  moved every later pointer by a page in some runs. They are set aside before the game starts.
- **rand()** keeps its state per thread; the harness seeds the game thread's (`sub_000EA0F2`).

What still differs: 5 words in pages `0x13EB000`, `0x13EC000` and `0x1485000`, set by tick 829 and still then.
`0x13EBFD8` and `0x1485394` hold D3D's vblank count, which starts from however many boot had on PC time; only
differences from them are used. `0x13EC300`, `0x13EC308` and `0x13EC9E8` hold one value, not traced. `STATE` in
`otogi.py` leaves those three pages out.

## Other tick rates
`Game(env={"RECOMP_LOGIC_FPS": "60"})` plays at that rate, but only in levels: a tick is 1/30 s in menus, loading and
story. For time, read the guest's clock (`u32` at `0x14D0020`, ms), not `ticks`. `at30(n)` is as long as `n` ticks at 30.
`rate(hz)` switches in a level, to compare from one same moment. `tests/e2e/rates.py` compares moves and fights;
[../core-game/logic-60fps-patch.md](../core-game/logic-60fps-patch.md) says what may be read from it.

## Menus
- **The game's own** are known by what is in memory (`../ui/game-menu-addresses.md`). `menus.press(g, "a",
  screen="Save")` presses and waits; `pick(g, "Options")` goes by name; `g.by_keyboard = True` plays with keys.
- **Ours** (F10, F1) are listed by `ui_dump` in `src/ui.cpp`: every control and text with its box, what of it can be
  seen, and the focus. `test_our_menus.py` walks the focus everywhere and fails on a control that cannot be reached,
  text cut off, or a focus that is not in view.
- Our menus belong to the render thread. The game thread asks (`harness.menus`) and waits; the render thread puts in
  the key or click, draws twice and makes the list itself (`menusDone`). Made on the game thread, the list raced with
  the drawing while F10 held the game: 1 run in 8 on a loaded PC found nothing focused; 24 of 24 passed after.
- **Animation** (`animation.py`): every tick of a transition is a picture, with three blended ones between two ticks at
  853x480 and 640x480. A test fails if 3 ticks in a row are the same to the last pixel (`frozen`), if a blended picture
  is not between its ticks (`uneven`), or if a tick differs from the approved run (`changed`). There is no limit on how
  far a tick may jump: the game cuts to grey itself when Start is pressed. Pictures repeat exactly on one PC but not
  between graphics cards, so approved runs stay in `logs/e2e/approved` on this PC, made by the first run.
- An open bug a test shows is marked with `pytest.xfail` after the check that finds it, so only that bug counts.

## Placing things, and the camera sweep
`world.py` puts the player, enemies and camera where a test wants them (`../core-game/player-enemies-camera.md`); `Session`
keeps these as steps, so they replay and save.

`left_out(g)` asks whether something in view is not drawn, as in issue #60. With the world frozen it draws three
pictures: as always, with the game's own view test opened to 2.9 radians (op `V`, read in `sub_00016A80`'s wrap), and as always again.
Points that differ in the second and not in the third are things the game left out. `sweep.py` does it in 24 directions from the player's
start and above every enemy, in every level:

2026-12-30, Windows, 16:9, one pass over 29 levels in under two minutes:
- With the fix for #60: from the player's start nothing is left out in any level. Above enemies, Mountain Gates (1 of 288 views) and Untamed
  Winds (3 of 96) leave out a few points at the edge. 4:3 does the same there (6 and 2 views), so it is the game's own: a few models
  reach out of the sphere it tests.
- With the fix taken out, `fov` 1: 40 views in Forbidden Mansion, Sea of Fire and Red Sea.
- It cannot see what is missing for another reason, such as distance, or a mesh that is never drawn.

## Sound
No audio device is opened under the harness, so runs are silent. `Game(wav=True)` records what would have played
through the toolkit's `RECOMP_AUDIO_WAV` tap, from the first tick. Movies are off (`RECOMP_NO_MOVIE`).

`sound.py` judges a recording second by second: silence of 3 s and more, noise (more than 0.35 of the samples change sign;
music and voices stay under 0.15 in Forbidden Mansion), and `music(g)`: pieces of the level's streams read from the disc, some 3 a
second there. Holding the two streams (`0x1318944`, `0x1318BAC`, state at `+0x1E8`: 2 plays, 3 held) brings it under 1
and the check sees silence. Command 3 at `+0x1EC` from outside hangs the game: it waits for a stop that never comes.

## The PC's clock
`Game(real=True)` leaves clocks, threads and the DISPATCH gate as a player has them; only the pad, the memory and the
steps are the script's. For faults that need real time: #59 comes from two threads side by side, and in stepped runs
they take turns, so it cannot happen there. Two such runs differ. Stepped runs keep the gate off
(`../core-game/dispatch-gate-default.md`): with it on the toolkit runs vblanks and timers on the PC's clock and they would not
repeat. `g.speed(0)` until the player stands makes it ready in 6 s. It stays silent: XAudio2 is muted, SDL gets its driver to nowhere.

## Interruptions and past bugs
2026-12-30. Each test was run against a build with its fix taken out, and fails there:

| Test | Without the fix |
|---|---|
| one slow picture (#15, #1): `g.slow_pass(300)`, at 60 fps | 1.00 picture a tick for good, not 2 |
| F10 four times, another resolution each time: sound stops and comes back | the sound plays on (1 s recorded in 1 s) |
| path in Forbidden Mansion (#14) | an edge of dirt: 5.4 against 0.9 |
| the Crimson King's mane in Palace of Gold's opening (#14, #41) | 0 red pixels against 3,388 |
| the falls in The Green Cave's opening (#42) | 13 from row to row, 33 across: stripes |
| dash attack at scale 2, d3d11 (#41) | 7.8 ms to draw, 1.3 standing |

- Also played: the game's own pause and looking at another window (the key held then does not stay down), four times each. No
  known bug is behind those two, so they have not been seen to fail.
- Music stopping by itself (#41, #59) is rare and random (3 of 8 runs of 200 s on Linux before the gate), so
  `test_music_plays_on` cannot tell a build without the gate; it was seen to fail only with the streams held.
- With F10 open a step would wait for ever, but the first frame after it opens is still handed over, and only at that one
  do the game and its sound stop: `g.held_frame()`.

## Addresses
- `0x13C9210`: the player's x, y (up), z, 3 floats. `0x13D3518`: what they are doing: 0 stands, 8 light attack.
- Health refills by itself, slowly: 1500 to 1683 in some 160 ticks.
- `0x1121394` and `0x1386AB0` (bytes): 1 while a scene plays. Opening shots set both, story intros (figures on black,
  e.g. Eternal Night) only the second, A Chilled Moon's opening only the first. Start skips a scene, some only after
  about 90 ticks, and another can follow. `take_control` taps it until neither is set and the stick moves the player: all 29
  levels get there within 10 s of their first live tick. A Chilled Moon opens on a boss that kills a player who
  stands still about 3 s later.
- `0x1E79B8`: the cull planes of the stage camera. Its first float in Forbidden Mansion is -0.734 in widescreen, -0.822
  without the fix for issue #60 (`tests/e2e/test_cull_planes_widescreen.py`).
- Buttons: B is the light attack, Y the great one, A jumps, Start skips the opening shots and pauses.
- Health 0 at `0x13D8BA8` kills: about 60 ticks later the menu opens on Restart Stage, which asks Yes / No (A twice).

## Cheats
God mode and the other per-frame cheats are now applied at Swap on the game thread (`cheats.tick`), not while the
render thread draws, so they never write in the middle of a game step.

## Tested
2026-12-29, Forbidden Mansion, 1,800 ticks (a minute of play) of fixed pseudo-random input:
- Windows: 10 of 10 runs the same, 56 s with 6 at once. WSL2 Ubuntu: 10 of 10, 79 s with 5 at once.
- Windows against Linux: the player and camera on all 1,800 ticks, and all of `STATE` (4,893 pages) at 30 points,
  are the same.
- Other inputs are noticed at tick 10. Another seed shows only once the level draws a random number: by tick 77 in
  Forbidden Mansion, at tick 282 in Sea of Fire. Forbidden Mansion goes live at tick 1222 in every run.
- Two recordings of the same run (Windows) are byte-identical over the part compared.
- About 7 ms a tick with two games running, so some 4 to 5 times real time.
- `run.py`: the 7 scenarios (enter, move, two attacks, pause and resume, death and restart, same play in slow motion,
  drawn or not) pass on Windows (74 s) and in WSL (86 s), run at the same time; 177 s with both builds.
- Seen in a strip of the light attack: the blended pictures move the body and sword, but the sword's trail changes only
  once a tick.
- Without the harness: Linux boots to the title at its normal pace. `zig build test` passes on both.

2026-12-30, with the menu tests: Windows 40 passed and 1 known bug (138 s), WSL 39, 1 known bug and 1 skipped (198 s), at
the same time, up to 6 games each; all 29 levels again on Windows. The known bug was the title ripple in 16:9
(`../renderer/widescreen.md`), the same on both; fixed since (#74). Before this, WSL's pictures were all black and nobody had looked
(`../linux/renderer-and-wslg.md`): earlier Linux results hold for the game's values only.

2026-12-30, with `test_world.py` and the ripple fix (#74): Windows 46 passed (82 s), WSL 45 and 1 skipped (152 s), no known bugs; all 29
levels again on Windows. The title's approved pictures were made anew, as the ripple after Start changed.

2026-12-30, still with the ripple fix, merged with main (the DISPATCH gate, the bottom row and the right column) and with the sound, interruption, past bug and
speed tests: Windows 60 passed (115 s), WSL 59 and 1 skipped (196 s), at the same time. The approved pages between stages were made
anew on both: main's bottom row fix stretches the lower band by a pixel (only rows below 352 differ).
All 29 levels again on Windows, and the sweep as before: 27 clean, the same 1 and 3 views in Mountain Gates and Untamed Winds.

2026-12-30, #71 to #75 merged together: Windows 60 passed (135 s), WSL 59 and 1 skipped (234 s), at the same time; the 44 approved
pictures of WSL are the same to the byte as before. Windows: 29 levels twice at 30 and at 60, the sweep as before, `perf.py bench`
not slower. WSL with `RECOMP_GFX=vulkan`: Forbidden Mansion on Zink (software Vulkan) looks as on OpenGL ES (0.3 of 255 apart), and the
fallback works. A new checkout's folder in WSL has no approved pictures: its first run approves what it sees.

### The agent, on a known bug
2026-12-30, Windows: `game-tester` got a player's words ("things at the edges vanish in widescreen") and a build without
the fix for issue #60. In 80 tool calls and 4.5 minutes it found flying enemies in Forbidden Mansion that vanish at both
edges (`14 rleft, 400 lup, 16 rright`: in view at tick 1861, gone at 1862), showed that `widescreen` 0 and the fixed
build do not, and read the too narrow planes. Its check became `test_cull_planes_widescreen.py`, which fails on that
build and passes on this one. It could read these notes, which describe that fix; the pictures are its own.

### Every level
2026-12-29, Windows, `levels.py`: each level twice, 600 ticks from its first live tick, 4 games at once. After the
vblank fix all 29 opened the right map and matched, in two passes over the list; none hung. Live at tick 1222 (Bamboo
Thicket, which is New Game, 918). A level fades in from black for its first 200 ticks or so. The pictures are from ticks 210, 330, 450 and 590.
WSL2 Ubuntu, 6 games at once: 29 of 29 as well, one pass, Palace.

| Level | Result | HP at the end | Seen |
|---|---|---|---|
| Bamboo Thicket | ok | 2000 | player in the bamboo forest |
| Forbidden Mansion | ok | 2000 | player in a dark rocky pass |
| Mountain Gates | ok | 2000 | player in the gardens |
| Ancient Capital | ok | 2000 | player by the houses; an intro shot of a statue at tick 150 |
| Palace of Gold | ok | 2000 | player in the gilded halls |
| A Clouded Moon | ok | 2000 | player by the bridges at night |
| Restless Sea | ok | 2000 | player by the wrecks, in pink flames |
| Tower of Water | ok | 2000 | player in a green valley |
| Floating Tomb | ok | 2000 | player among the graves |
| The Green Cave | ok | 2000 | player in a dark cave |
| Spirit Wood | ok | 2000 | player in the green forest |
| Untamed Winds | ok | 2000 | player in a dark forest |
| Valley of Flames | ok | 2000 | player in a torchlit cave, a large enemy close by |
| Scarlet Path | ok | 2000 | player in a torchlit cave, a black ring around him |
| Sea of Fire | ok | 428 | player, then burning in the lava |
| A Chilled Moon | ok | 0 by 313 | player in the snow, a defeat cutscene, the game over menu |
| Eternal Night | ok | 2000 | player in the courtyard at night |
| Darkfire Cave | ok | 0 by 390 | player in the purple cave, then the game over menu |
| Golem's Ravine | ok | 2000 | player in the ravine |
| Inner Sanctum | ok | 2000 | player in the halls with blue lamps |
| Red Sea | ok | 2000 | player by the bridges under a red moon |
| Lair of Fire | ok | 2000 | player, then hanging over the lava |
| Canyon of Death | ok | 2000 | player among blue crystals |
| Forest of Wind | ok | 0 by 282 | player on the plain, black, then the game over menu |
| Spirit Tower | ok | 1977 | player among tree stumps |
| Valley of Prayer | ok | 0 by 466 | player at dusk, smoke, then the game over menu |
| Sealed Palace | ok | 2000 | player in the blue stone hall |
| Ethereal Palace | ok | 0 by 257 | player in a courtyard, then the game over menu |
| In the Heavens | ok | 0 by 466 | player on the rocks in the sky, falling, a defeat cutscene |

The six deaths come at the same tick in every run; refilling HP between inputs does not prevent them. With other inputs (`--inputs`) these also matched,
and the player lived all 600 ticks in Valley of Prayer (1), Darkfire Cave, Forest of Wind, In the Heavens (2) and
A Chilled Moon (5). In Ethereal Palace none of seven inputs lived; the longest was 487 ticks (5).

## Open
- Each level was played for 20 s from its start. Later parts, bosses, endings and most cutscenes may hold more waits
  inside a tick.
- The MCP server was only run on Windows: WSL's Python has no `mcp`, so its test is skipped there. The session layer
  under it is tested on both.
- Not played by hand without the harness since these changes. Started that way on Windows (2026-12-30, muted, `RECOMP_PAD_SCRIPT`): title and
  menus for 26 s, 144 pictures a second on a 144 Hz screen, DISPATCH gate on, no error.
- `seeds/manual.h` gained seven functions, so a checkout needs a re-lift
  (`../core-game/relift-after-manual-header.md`).
