# Pad input: dead zones, button map, the modern-pad adapter and multi-pad merge

Area: core-game · Status: fixed · Issues: #17 · Stages: none (milestone M4) · Updated: 2026-12-21

## Summary
Host pads (through SDL3) become the game's pad. `src/pad.zig` adapts a modern pad to Otogi's controls (the right stick is inverted and starts past the game's 40% dead zone). Every host pad plays the one guest pad.

## Where
- Guest: `0x44060` (reads the pad: `(raw + 0.5) / 32767.5`, dead zone), Controller Config (Type A).
- Host: `src/pad.zig` (`hostPad`, `merge`, `camSign`); `src/input.zig` (`poll`, `camera`).
- Settings / env: `RECOMP_CAM_INVERT` (0 keeps the original), `RECOMP_CAM_INVERT_Y` (1 flips the vertical back), `cam_invert_y`.

## Fix
Commit `01d2a89` (M4: controller-first input), `src/pad.zig`:
```zig
/// A modern pad on Otogi's controls (XINPUT_GAMEPAD: buttons, 8 analog
/// buttons A B X Y Black White LT RT, then LX LY RX RY).
/// - LB/RB press LT/RT too. The host maps them to Black/White, which Otogi
///   does not use; its lock-on and dash are the triggers (Controller Config).
/// - The right stick turns the view the modern way: Otogi orbits the camera
///   (right turns the view left, up looks down) and has no option for it.
///   RECOMP_CAM_INVERT=0 keeps the original.
```
Commit `6d325d9` (Add cam_invert_y to flip the right stick's up/down) added the vertical flip: `Setting cam_invert_y (Settings > Invert camera up/down): flips the right stick's up/down from what cam_invert gives`.

Commit `fa4dbca` (Move the window and input to SDL3; make the keyboard work) added `pad.merge`, with a test in `src/pad.zig`.

## Details
- Input: pads and keyboard through SDL3 (`src/input.zig`, below). The game reads its pad in `0x44060`: `(raw + 0.5) / 32767.5`,
  a 40% dead zone per axis, buttons pressed above 0x1E. Controls (Options > Controller Config, Type A): LT lock-on,
  RT dash, A jump, B small attack, X spell, Y great attack. `src/pad.zig` adapts a modern pad: LB/RB also press
  LT/RT (Otogi does not use Black/White), the right stick is inverted on both axes (Otogi orbits the camera;
  `RECOMP_CAM_INVERT=0` keeps it; `RECOMP_CAM_INVERT_Y=1` flips the vertical back, issue #17) and starts at the game's 40% past a 15% host dead zone. Rumble goes to the host
  pad (`XInputSetState`, motors at feedback+66; `SDL_RumbleGamepad` on the host).
- Every host pad plays the one guest pad (`pad.merge`: buttons OR-ed, each axis from the pad pushing it
  furthest). That removes the "which slot" question, and a pad that shows up twice (the real one plus a
  DS4Windows or Steam Input copy) does no harm. The render thread polls after each event pump; the game
  thread reads the last state under a lock.
