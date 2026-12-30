# 60 fps logic: `logic_fps`, what the xemu patch does, and what it leaves too fast

Area: core-game · Status: reference (experimental setting) · Issues: discussion #44
Stages: all 29 · Updated: 2026-12-30

## Summary
`logic_fps = 60` or `72` runs the game's own logic that often, not just the picture. The game has a step length for
this (`0x1C008C`), but about 50 functions move by a fixed amount a tick and ignore it: `src/logic_rate.zig` corrects
them. At 30, the default, nothing changes: all 29 levels are the same in memory as in a build without this.

## Where
- Guest `0x1C008C`: the step, a float in 1/30 s. 1.0 on NTSC; start-up (`0x11140`) writes 1.2 on 50 Hz PAL.
- Guest `0x42DE0`: a level, from its loading to its end. The rate applies in here only.
- Guest `0x42770`: one tick of play. `0xF4D00`: Swap.
- Host: `src/logic_rate.zig` (all of it), `readPads` called from `src/manual.zig`, `src/pacer.zig` (`easeDiv`,
  `wholeSteps`, `anchor`), pacing in `src/gl_hle.zig` (`renderThread`), clock in `src/harness.zig` `tick`.
- Settings / env: `logic_fps`, `RECOMP_LOGIC_FPS`. `RECOMP_LOGIC_RAW=1`: the step alone, nothing corrected (the xemu
  patch as it is), to compare with.
- Measuring: `tests/e2e/rates.py`.

## The xemu patch
By theboy101 (YouTube `znLcB0qYBII`, a patched `default.xbe`); read as bytes only, never run. Against our disc's
file 18 bytes differ. The 20-byte IPS in `icup321/XboxGraphicalPatches` holds exactly the first two:

| file offset | address | change | what |
|---|---|---|---|
| `0x5A5D` | `0x15A5D` | 02 -> 01 | interval: every second vblank -> every vblank |
| `0x1B00AE` | `0x1C008E` | 80 -> 00 | step: 1.0 -> 0.5 |
| 16 other bytes | `0x1B849`, `0x42968`, `0x31DE9`, `0x31DF9`, `0xE5955` | | widescreen and the media check, not frame rate |

So twice the ticks, each half as long. Timers and animation follow the step; what ignores it runs twice as fast:
enemies turn, home and fall at double speed, magic drains twice as fast, the jump is over 19% sooner.

The `hakuX` mod (`rfandango/hakuX`) leaves the step alone and blends the picture, which our `framerate` already does
([../renderer/frame-interpolation.md](../renderer/frame-interpolation.md)). The two settings stack.

## How it is corrected
`s` is the step (0.5 at 60, 0.417 at 72). `beat` is true 30 times a second.

| Way | For | Example |
|---|---|---|
| scale arguments | acceleration x s², limit x s, "a share 1/div of the way" -> `1 / (1 - (1 - 1/div)^s)` | `0x68660` |
| `slower(at, by)` | a fixed amount added a tick: take `by x (1 - s)` off first | `0x86360` |
| `onBeat` | what works in whole ticks runs on the beat, with the step at 1.0 meanwhile | `0x37070` |
| `ownMove` | an attack that moves the enemy itself: keep `s` of how far it went | `0x4D150` |
| blend the change | something that settles between two forces: scaling one of them moves where it settles | `0x7C5D0` |

What each hook is for is in the comment above it. By area:
- **Enemies.** The shared helpers `0x684A0`, `0x68520`, `0x68620`, `0x68660`, `0x68910` cover some 160 AI states.
  Table speeds are read directly by `0x5A310`, `0x5A450`, `0x5D300`, `0x65170`. `0x5D300` uses `+0x264` as a speed, not an
  acceleration, so scaling the table once would be wrong. Falling and whole 300-unit steps: `0x6CAC0`. Age
  (`+0xD0`) counts on the beat: `0x47FE0`, `0x463F0`. Leaps and curves: `0x52560`, `0x4FFF0`.
- **Player.** Time in state `0x8C730`, magic `0x81100`, jump buffer `0x8A0B0`, wind `0x8E710`. The player's table is
  scaled by the game as it loads (`0x881E0`).
- **Camera.** `0x7C5D0`, `0x86400`, shake `0x86360`.
- **On the beat.** The stage's script `0x26BF0`, particles and trails `0x37070`, weather `0xD5370`, water `0xDB930`,
  debris `0x2A5B0`, lights `0x1E920`, waves `0x35470`, slow motion `0x11330`, HUD motes `0x18710`.
- **Cloth and hair.** `0x96180` (small steps left over at 72 come later), `0x92D90`.
- **Rumble.** `0x2FB90` plays one entry of a pattern a read.

### What the beat breaks
What a script sets on the beat and something else uses every tick needs a rule for the ticks between:
- Platforms (`0x28000`): how far one moved must be 0 then, or whoever stands on it goes twice as far (Restless Sea).
- Hair (`0x92D90`): the script's push at `+0xD30` is cleared once used and must be repeated. Lair of Fire has an
  updraft (`0x1D8E10` = 271) that this push cancels; without it the hair stood straight up at 60 and 72.

### Why only levels
The title, menus, story (`0x1B8B0`), questions (Swap returns to `0xB0046`), saving and game over are loops of their
own with fixed amounts a turn, so at 60 the main menu's background scrolled twice as fast. They stay at 30.
Loading must have play's step: each model node copies it. With loading at 30 the jump lasted 0.85 s, not 1.20.

## Tested
2026-12-30, Windows (RX 6700 XT); the scenarios of `tests/e2e` also in WSL2.
- At 30: 29 of 29 levels the same in memory as a build of `45607f3`, without this. `zig build test` passes; `tests/e2e`: Linux
  59 passed, 1 skipped; Windows 58 of 60. The other two count blended pictures on the PC's clock and failed only while
  Linux ran beside them: alone, 3 of 3 passes with this and without it.
- All 29 levels load and take the same scripted moves, attacks and spells at 30, 60 and 72: no crash or hang in 87 runs.
- A picture of each level at each rate: the same but for enemies in other places.
- Forbidden Mansion, entered at each rate:

| | 30 | 60, raw | 60 | 72 |
|---|---|---|---|---|
| walk, 1 s | 6150 | -1% | -1% | -1% |
| light / great attack | 1.07 s / 1.57 s | -3 / -2% | -3 / -2% | -2 / -2% |
| jump height / time | 2156 / 1.20 s | +8 / -19% | 0 / -6% | -1 / -7% |
| dash | 5595 | 0% | 0% | +3% |
| camera turn, 1 s | 1.55 rad | +11% | -1% | -1% |
| four light attacks | 1.87 s | -4% | -4% | -3% |
| magic drained in 3 s / after a spell | 90 / 184 | +100% | 0% | 0% |

- Opening scenes on all levels: within 0.2 s (A Chilled Moon's second cut 0.8 s).
- Enemies change state at the same age to the tick (Forest of Wind: 65, 85, 105, 125) and cover the same ground.
- A rumble pattern of one second: 1.0 s at each rate, 0.5 s raw.

`rates.py` fights, 5 seeds, first second, against 30 (2026-12-30, #71 to #75 merged). Enemies' turning, raw / 60 / 72: Sea of Fire
+14 / -2 / +13%, Eternal Night +56 / 0 / -14%, Untamed Winds +91 / +7 / -6%. Falling stays off in places: Untamed Winds +21 / +18% at 60 / 72,
Sea of Fire -21% at 72, Eternal Night -14% a second at both. Before `in_level` was kept at 30 too, these fights stayed at 30 and only took more
steps, corrected or not (raw and 60 came out the same): older results of them mean nothing.

Comparing fights needs care: random numbers come in another order, so an enemy picks another move, and one hit changes
the rest. The game also reseeds in some levels, so `seed` alone gives the same fight again: move the player first.
`rates.py` fights switch the rate mid-level, where the player's table keeps the old step: do not read the player's own
movement or knock-back there.

## Open
- Not measured: bosses beyond their first moves, shops and equipment, how long a lock-on or invincibility lasts,
  sounds started twice. Played by hand at 60 on 2026-12-30 in the first two levels, no fault seen; 72 not yet.
- Not corrected, seen in the code only: boss moves `0x4E640` and `0x508E0` (`+0x16C`), `0x524D0`; effects at
  `age & 7` can start twice (`0x46180`, `0x558E0`, `0x6A970`, `0x6CAC0`); `0x14D10`, `0x171A0`.
- The jump ends 6 to 7% sooner: the arc is the same, the landing takes two ticks whatever the rate.
- A random choice made every tick comes up more often.
- `0x6EF50` waits for a stopped sound to say so; a player's log at 60 (branch `research/uncap-fps`) shows it never
  ending. `sub_0006EDF0` in `src/manual.zig` gives up after a second. Why it happens is not known.
