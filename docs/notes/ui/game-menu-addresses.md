# The game's own menus in memory: screen, cursor, words, question box

Area: ui · Status: reference · Issues: #14, #16 (checked, see Tested) · Stages: none · Updated: 2026-12-30

## Summary
Which screen the game shows, what its cursor is on and what it asks can be read from memory. `tests/e2e/menus.py`
does so, and the menu tests press buttons by what is on screen instead of guessing from pictures or counting ticks.

## Where
- Guest: the return address on the stack at Swap (`sub_000F4D00`) tells the screen, as each has a loop of its own:
  `0xD3D68` title, `0xD3737` title menu, `0xB6971` the menu between stages, `0xB0046` a question, `0xC4DB8` saving,
  `0xD01D1` and `0xD0012` loading, `0x1BD02` story, `0x15287` play, `0xB2114` game over, `0xCEE2F` trailer.
- Host: `src/gl_hle.zig` Swap keeps it in `harness.swap_from`; op `E` of `src/harness.zig` hands it out.
- Scripts: `tests/e2e/menus.py` (`LOOPS`, `screen`, `items`, `item`, `question`, `press`, `pick`).

## Details
| Address | What |
|---|---|
| `0x13DAD00` | words of the menu between stages: 64 records of 27 u32: id, text address (UTF-16), x, y, width, line height, size, alignment, ARGB |
| `0x714DC8` | cursor of its first page; one record of `0x16C` bytes a page |
| `0x7168CC`, `0x716A38` | cursor on the Save and the Load page, among the 3 rows on show |
| `0x13EBC94` | the slot in the first of those rows |
| `0x1D80E0` (u8), `0x13EC284` | paused, and the pause menu's cursor |
| `0x13DACD0` | the game over menu's cursor |
| `0x13D9B10`, `0x13D9B40` | a question box is up, and its text (UTF-16; it can hold more than is shown) |
| Swap's stack pointer + `0x1C` | the title menu's cursor: 0 New Game, 1 Load Game |
| `0x2F5788` | the level that is loaded; 0 once the player is dead, until the restart has loaded |

- The number of the stage reached (`STAGE` in `otogi.py`) is not the level played: Cleared Stages loads another one.
  Use `0x2F5788`.
- Menus drop buttons while they fade in: about 60 ticks at the first page after a load, 9 in the pause menu, 160
  at the title menu after Start. `press` taps again, but only while nothing at all has changed.
- Cleared Stages is locked until a stage is cleared and the hub is loaded after that.
- The first visit to the shop opens with a speech; A skips it.
- Left alone, the title starts the trailer at about tick 1506 (`../core-game/xmv-movie.md`).

## Tested
2026-12-30: see "Menus" in `../toolchain/test-harness.md`.

## Open
- Shop and equipment pages are walked to and back from; buying, selling and equipping are not tried.
