# Rebinding keys, mouse buttons and pad buttons (Discussion #40)

Area: core-game · Status: fixed · Issues: Discussion #40 · Stages: none · Updated: 2026-12-22

## Summary
Every key, mouse button and pad button can be bound to any Xbox control, in the launcher's Settings and the pause menu's Controls tab. The toolkit's key map is untouched: a pressed key is translated into the Windows key code the toolkit's map already has for the bound control.

## Where
- Table, names, swap, defaults, tests: `setup/logic.zig` (`controls`, `keys`, `pad_slots`, `mouse`, `keyTable`, `swapped`, `caught`, `tabRows`).
- Game: `src/input.zig` (`rebind`, `key_vk`, `pad_slots`, `mouse_map`), `src/pad.zig` (`remap`, `slotsDown`), `src/settings_menu.zig` (capture, `catchPad`, `resetControls`).
- Launcher: `setup/main.zig` (`key-sc`, `key-vk`, `pad-slot` commands), `setup/window.cpp` and `setup/window_sdl.cpp` (send them).
- Settings / env: `key_<control>`, `pad_<control>`, `mouse_left` ... `mouse_side2` (`RECOMP_KEY_A` ...).

## Details
- One line per control and device in `settings.ini`; empty or missing is the default, which is the map the game always had (Z X C V, Q E, 1 3, arrows, Enter, Backspace, Shift, Ctrl, WASD, IJKL; keypad 8 4 2 6 and the right Shift and Ctrl stay as extras while their control is on its default key).
- Keys are named by us (`logic.keys`: SDL scancodes, which are the USB usage numbers, plus the Windows key code for the Win32 launcher). Not in the table, so never bindable: Esc, F1, F10, Alt, and `;` (a comment in `settings.ini`).
- Pad: the 16 pad slots are `pad.Pad`'s own order (analog A B X Y Black White LT RT, then the button bits), the same as the 16 first controls, so a pad binding is a permutation and `pad.remap` applies it. The sticks are not rebindable. The pause menu reads the physical buttons before the remap, so a bad binding cannot lock anyone out.
- A binding that collides swaps with the other control (`logic.swapped`). Mouse values are the control (a, b, x, y, black, white, lt, rt).
- Capture: a row shows "Press a key or button (Esc cancels)". The game catches keys in `settings_menu.keyEvent` and pad buttons in `input.poll` (new presses only, so the A that opened the row is not caught, and the pad is ignored until the caught button is let go). The launcher gets them as commands from the window code.
- Saving a binding calls `input.rebind` (render thread), which rebuilds the tables from the `RECOMP_*` variables.

## Tested
- `zig build test`: defaults equal the old map, names round-trip, swap, reserved keys, reset, `pad.remap`.
- Game, by script (PostMessage, PrintWindow): F10 > Settings > Controls shows Reset and the Keyboard rows; Enter on Jump
  shows "Press a key or button (Esc cancels)"; X then saved `key_a = X` and swapped `key_b = Z`; Reset put both back.
- Launcher: after a caught key or pad button the rest of that frame's commands are dropped (`Ui.swallow`), else the
  Enter, Space or A that was caught also clicked the focused row and started capture again. Not run on screen.
- Not run: a real pad, the launcher window, the Linux (SDL) launcher.
