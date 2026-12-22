# Camera speed setting and mouse camera (Discussion #40)

Area: core-game · Status: fixed · Issues: Discussion #40 · Stages: none (milestone M4) · Updated: 2026-12-21

## Summary
The right stick's floats set how fast the camera turns; `cam_speed` scales them past full throw, and the mouse adds its travel since the last read. The game's own camera still swings back behind Raikoh when the stick is let go.

## Where
- Guest: `0x44060(pads)` (the stage loop passes `0x1120FB8`; 0 means `0x1387108`); `0x2FBA1` (merges ports into `0x1120E90`, floats at `0x1120EA4`); `sub_00090390`, `sub_0008FFD0` (input history, 256-frame ring at `[0x13D9960] & 0xFF`).
- Host: `src/manual.zig` (wraps `0x44060`), `src/input.zig` (`camera`, `mouse_k`), `src/pad.zig` (`camSign`).
- Settings / env: `cam_speed` (1, 1.5, 2, 3), `mouse_camera`.

## Fix
Commit `029f21d` (Add field of view, camera speed and mouse camera settings), `src/input.zig`:
```zig
/// Stick floats per mouse count, before cam_speed.
const mouse_k = 0.04;
```
and the mouse travel into the stick:
```zig
const add = [2]f32{ d[0] * mouse_k * pad.camSign(false), -d[1] * mouse_k * pad.camSign(true) }; // SDL's y grows downward
```

## Tested
- Measured in m001 with a 1 s full push (eye `0x1386AB4` logged every 5 game frames): about 88 degrees at 1x, 220 at 3x.

## Details
- Camera speed and mouse camera (Discussion #40; `cam_speed`, `mouse_camera`): `0x44060(pads)` (the stage loop
  passes `0x1120FB8`; 0 means `0x1387108`) fills a 0xDC-byte record per port: XInput sticks i16 at +10 (LX LY RX
  RY), the same as floats past the dead zone at +20. `0x2FBA1` merges the ports into `0x1120E90` (each axis the
  one pushed furthest; floats at `0x1120EA4`) and `sub_00090390` hands the right stick's floats to the input
  history (`sub_0008FFD0`, a 256-frame ring at `[0x13D9960] & 0xFF`) unclamped. The floats set how fast the camera
  turns; it turns only while the i16 stick is pushed too, and swings back behind Raikoh when let go (the game's
  own camera; there is no free look to keep). `manual.zig` wraps `0x44060` and `input.camera` scales port 0's
  right-stick floats by `cam_speed`, past full throw. Measured in m001 with a 1 s full push (eye `0x1386AB4`
  logged every 5 game frames): about 88 degrees at 1x, 220 at 3x. The mouse adds its travel since the last
  read (`mouse_k` = 0.04 per count, signs as `pad.camSign` gives the stick) and pushes the i16 to full that way.
  SDL relative mouse mode holds the pointer while no menu is open (`input.poll`); its buttons press B, LT, Y, X
  and RT (`mouse_map`) in `xbox_InputGetState`.
