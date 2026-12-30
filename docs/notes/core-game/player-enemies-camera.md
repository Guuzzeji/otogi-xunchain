# Player, enemies and camera in memory: place them, freeze the world, fly the camera

Area: core-game · Status: reference · Issues: #60
Stages: any · Updated: 2026-12-30

## Summary
Where the game keeps the player, the enemies and the camera, which of the copies can be written, and the byte that
holds the world still without the pause menu. `tests/e2e/world.py` uses all of it; no change to the game was needed.

## Player: object `0x13C91D0`
- `+0x10` world matrix; `+0x40` (`0x13C9210`) the position in it: made each tick, a write is lost.
- `+0x60` (`0x13C9230`): 3 f32, the position the game goes by. A write stays; the player then falls to the ground.
- `0x13D3AD8`: f32, facing, half a turn from the way they walk (`atan2(dx, dz)`). `0x13D3ADC` is a copy.
- `0x13D8BA8` health f32, `0x13D8BB0` its maximum u32, `0x13D3518` the action.

## Enemies: `0x1388690`, `0xDE0` bytes each
64 slots are read; that the game has no more is not proven. A slot fills as the player gets near.

| Offset | What |
|---|---|
| `+0x08` | health, i32. Writing 0 kills: it plays its death, and the health stays 0 |
| `+0x10` | 16 bytes, cleared when the behaviour is switched |
| `+0x38` | action (animation), u16 |
| `+0x58` | position, a copy |
| `+0xD4` | distance to the player, f32 |
| `+0x129`, `+0x12A` | behaviour now and before, u8 |
| `+0x1A0` | world matrix |
| `+0x1F0` | position, 3 f32; a write moves it at once |
| `+0x200` | facing, f32 (a write was not tried) |

`sub_00046CF0(enemy, behaviour, f32)` switches the behaviour, called from 339 places: old one to `+0x12A`, new one to
`+0x129`, the f32 to `+0xB8`, 0 to `+0xCC` and `+0x10..+0x1F`. Doing the same writes from outside works. Numbers seen: `0x0D`
stands, `0x11` comes for the player, `0x12` closes in, `0x17` attacks, 0 attacks and lands. They differ by kind: the one in A Chilled
Moon answers with `0x16`, and the first one in Forbidden Mansion stays where it is with `0x11` and `0x12`.

**Enemies are made only out of view.** `sub_00045610` tests a sphere of 3,000 round the place with `sub_000167B0` and waits
while it is in view. So what counts as in view changes the play: with the wider planes of the fix for #60, 16:9
and 4:3 no longer have the same enemies at the same tick. Forbidden Mansion, after `take_control`: slots 0 and 3 in 4:3, only 3 in
16:9; without the fix both have 0 and 3. This is the game's own rule, applied to the picture that is really shown.

## Camera: `0x1386AB0`
`+0` mode (0 angles, 1 looks at a target), `+4` eye, `+0x10` pitch (down is positive), `+0x14` yaw (0 is +z, grows to +x), `+0x18`
roll, `+0x34` target, `+0x40` right, `+0x4C` up, `+0x58` forward (3 f32 each), `+0x70` view matrix, 4x4. `sub_00012860`
builds it in the update; drawing (`sub_000428A0`) reads it, and makes the cull planes (`sub_00016A80`) from it. Set
between the two with the world still, picture and planes both follow.

## Holding the world
The stage loop `sub_00042DE0` draws, swaps, then updates (`sub_00042770`).
- `0x1D80E1`, u8: not 0 skips the update of the world, camera included. No menu. Back to 0 and the game goes on.
- `0x1D80E0`, u8: the pause; also draws the pause menu.
- `0x1D80E3`, u8: 0 hides the on-screen display. Subtitles still run while frozen.

## Tested
2026-12-30, Windows and WSL2, `tests/e2e/test_world.py`. A view matrix computed from eye, yaw and pitch equals the
game's own to 0.016 in the translation. Written enemies were tried in Forbidden Mansion, Sea of Fire, Darkfire Cave and A Chilled Moon.

## Open
- Making an enemy appear (spawning) was not tried.
- Behaviours a kind does not have were not tried for all kinds.
