# Test harness: play the game from a script, the same way every time

Area: toolchain · Status: reference · Issues: none
Stages: Bamboo Thicket (m000), Forbidden Mansion (m001) · Updated: 2026-12-29

## Summary
With `RECOMP_HARNESS=<port>` the game is stepped tick by tick by a Python script, hidden and silent, and two runs
with the same inputs and seed give the same game state after every tick. Everything runs on your own PC from your
own disc files; nothing of it is in CI, which has no disc.

## Where
- Host: `src/harness.zig`: the connection, the clock, the sound thread's turn. `src/manual.zig`: the guest waits
  it takes over. `gl_hle.zig` Swap calls `harness.tick()`.
- Toolkit: `g_xbox_virtual_ns` (`kernel_hal.c`), `xbox_HarnessTimers` (`kernel_bridge.c`), `xbox_ReserveThreadTibs`
  (`xbox_memory_layout.c`), `mcpx_apu_catch_up` (`apu_core.c`). All do nothing while the clock is 0.
- Scripts: `tests/e2e/otogi.py` (client, standard library only), `tests/e2e/repeat.py` (do runs match?).
- Env: `RECOMP_HARNESS`, `RECOMP_HARNESS_SHOW=1` (show the window), `OTOGI_EXE` (which build the client runs).

## Use
```sh
zig build -p logs/e2e/build
OTOGI_EXE=logs/e2e/build/bin/otogi.exe .venv/Scripts/python tests/e2e/repeat.py --jobs 6
```
```python
from otogi import *
with Game("mine", wav=True) as g:      # logs/e2e/mine: log, saves of its own, audio.wav
    enter_level(g, "Forbidden Mansion")  # New Game, hub, the level; returns on its first live tick
    g.step(30, "lup+a")                # 30 ticks with the stick up and A held
    print(g.f32(HP), g.f32(EYE[0]))
```
`logs/e2e/<name>/game` is a link to `game/`; saves go to `logs/e2e/<name>/home`, never to the player's.

Levels go by the names the game's stage menu shows; `LEVELS` in `otogi.py` maps the 29 of them, in story order, to
their ids (`map/mNNN`). They come from `menu/message/us/name/stage.msg`: records of id, name and text offsets.

## Details: what makes runs repeat
The game steps once per Swap. The harness acts at the end of Swap on the game thread, and what used to follow the
PC's clock follows the tick count instead. Each of these made runs differ until it was handled:

- **Clocks.** TSC, performance counter, system time and `KeTickCount` come from `g_xbox_virtual_ns`, 1/30 s a tick.
  The guest reads `KeTickCount` in place (`0x14D0020`); a host thread refreshed it every ms, so it differed from
  the first tick. The harness writes it with each clock move.
- **Vblank, DPCs, kernel timers.** The toolkit's timer thread ran them on PC time. After boot
  `xbox_HarnessTimers` runs them on the guest thread that moved the clock, twice a tick (60 Hz). Without vblanks
  the menu stays on "Now Saving...".
- **The sound chip.** The APU thread renders the periods due by the clock and the harness waits until it is idle,
  interrupts and their DPCs included.
- **The sound streamer** (`sub_00072DA0`, the game's only other thread, object `0x602E20`) slept 33 ms between
  passes; now it runs one pass a tick while the game thread waits.
- **Waits inside a tick.** With the clock standing still these loops never end, so each poll moves time on:
  `sub_00072E60` (polled at `0x78037`) and `sub_00072A50` wait for the streamer; `sub_000728C0` (from `0x731DA`),
  `sub_0006EDF0` (from `0x6EEA0`, `0x6EEF0`, `0x6EF50`) and DirectSound's `sub_0012D13B` (from `0x12DC1F`) wait
  for a voice to stop. A hang in a new place is probably another such loop: `RECOMP_WATCHDOG_SECS` shows it.
- **Heap.** The toolkit's helper threads took 288 bytes each from the guest heap whenever they started, which
  moved every later pointer by a page in some runs. They are set aside before the game starts.
- **rand()** keeps its state per thread; the harness seeds the game thread's (`sub_000EA0F2`).

What still differs: 5 words in pages `0x13EB000` and `0x1485000`, set once at boot (they look like the save file's
time from the PC). `STATE` in `otogi.py` leaves those two pages out.

## Sound
No audio device is opened under the harness, so runs are silent. `Game(wav=True)` records what would have played
through the toolkit's `RECOMP_AUDIO_WAV` tap, from the first tick. Movies are off (`RECOMP_NO_MOVIE`).

## Cheats
God mode and the other per-frame cheats are now applied at Swap on the game thread (`cheats.tick`), not while the
render thread draws, so they never write in the middle of a game step.

## Tested
2026-12-29, Forbidden Mansion, 1,800 ticks (a minute of play) of fixed pseudo-random input:
- Windows: 10 of 10 runs the same, 56 s with 6 at once. WSL2 Ubuntu: 10 of 10, 79 s with 5 at once.
- Windows against Linux: the player and camera on all 1,800 ticks, and all of `STATE` (4,893 pages) at 30 points,
  are the same.
- Another seed is noticed at tick 0, other inputs at tick 10. Forbidden Mansion goes live at tick 1222 in every run.
- Two recordings of the same run (Windows) are byte-identical over the part compared.
- About 7 ms a tick with two games running, so some 4 to 5 times real time.
- Without the harness: Linux boots to the title at its normal pace. `zig build test` passes on both.

## Open
- Only Bamboo Thicket and Forbidden Mansion were played. Other stages, bosses and cutscenes may hold more waits inside a tick.
- Not played by hand on Windows without the harness since these changes.
- `seeds/manual.h` gained six functions, so a checkout needs a re-lift
  (`../core-game/relift-after-manual-header.md`).
