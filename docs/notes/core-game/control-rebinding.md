# Rebinding keys, mouse buttons and pad buttons (Discussion #40)

Area: core-game · Status: fixed · Issues: Discussion #40 · Stages: none · Updated: 2026-12-22

## Summary
Every key, mouse button and pad button can be bound to any Xbox control, in the launcher's Settings and the pause menu: the Keyboard tab (a drawn keyboard, then the mouse buttons) and the Controller tab (a pad picture). The toolkit's key map is untouched: a pressed key is translated into the Windows key code the toolkit's map already has for the bound control.

## Where
- Table, names, swap, defaults, tests: `setup/logic.zig` (`controls`, `keys`, `pad_slots`, `mouse`, `keyTable`, `swapped`, `caught`, `tabRows`).
- Game: `src/input.zig` (`rebind`, `key_vk`, `pad_slots`, `mouse_map`), `src/pad.zig` (`remap`, `slotsDown`), `src/settings_menu.zig` (capture, `catchPad`, `resetControls`).
- Launcher: `setup/main.zig` (`key-sc`, `key-vk`, `pad-slot` commands), `setup/window.cpp` and `setup/window_sdl.cpp` (send them).
- Settings / env: `key_<control>`, `pad_<control>`, `mouse_left` ... `mouse_side2` (`RECOMP_KEY_A` ...).

## Details
- One line per control and device in `settings.ini`; empty or missing is the default, which is the map the game always had (Z X C V, Q E, 1 3, arrows, Enter, Backspace, Shift, Ctrl, WASD, IJKL; keypad 8 4 2 6 and the right Shift and Ctrl stay as extras while their control is on its default key).
- Keys are named by us (`logic.keys`: SDL scancodes, which are the USB usage numbers, plus the Windows key code for the Win32 launcher). Not in the table, so never bindable: Esc, F1, F10, Alt, and `;` (a comment in `settings.ini`).
- Pad: the 16 pad slots are `pad.Pad`'s own order (analog A B X Y Black White LT RT, then the button bits), the same as the 16 first controls, so a pad binding is a permutation and `pad.remap` applies it. The sticks are not rebindable. The pause menu reads the physical buttons before the remap, so a bad binding cannot lock anyone out.
- Tabs (`logic.Tab`): display, graphics, camera (was controls), keyboard, controller, other. Each binding's `Known.tab` puts it on Keyboard or Controller; each of those has its own Reset (`reset_keyboard`, `reset_controller`, `withControlDefaults(text, tab)`), below the picture so the picture is at the top of the page.
- Controller tab picture (`logic.padMapRml`, `theme.rcss` `.padmap`): `setup/assets/art/pad.png`, Kenney's Input Prompts Xbox One silhouette (CC0, `controller_xboxone.svg`) with View/Menu holes (a mask), bumpers and triggers added, rendered white to a PNG with Edge headless (`--default-background-color=00000000 --screenshot`), tinted by `image-color`. Its 52 x 48 units (from 6, 2 of the 64-unit drawing) are 0.65em each; a transparent `.part` sits over each button (positions from the SVG's subpath bounds) and turns gold. A callout per physical button down each side (LT LB Back LS d-pad; RT RB Start Y X B A RS). Ids and clicks are per physical button (`pm-<sdl name>`, `bind:@<sdl name>`); `bindKey` turns that into the control the button plays now, so the markup never changes on a rebind and the focus stays. `formValues` fills each callout with that control's label. Highlight: `#pm-x:focus-visible ~ .pad .p-x` (RmlUi sibling combinator), so no code. Navigation is RmlUi's spatial `nav: auto`.
- PNGs in the game: RmlUi's GL3 renderer reads only TGA, so `src/ui.cpp` decodes `*.png` with `setup/png.zig` (`ui.zig` `ui_png`), as the Linux launcher does.
- Keyboard tab picture (`logic.kbMapRml`, `.kbmap`): a full keyboard of divs (`kb_rows`: x, y in key widths of 3.5em, name, scancode, width; keys `logic.keys` lacks are dim), each key a control has writing `Control.short` on it, and the 24 controls below (`kb_cols`, three columns of eight, in a list that scrolls on its own: `.kblist`), each showing its key (`bind-key_*`). `keyControls` gives each scancode its control, `extras` included while their control keeps its default key. Bound keys get `data-c="key_<id>"` (`ui_attr`); the hovered or focused callout's `data-light` lights the key with that `data-c` (class `lit`, set by `fitPictures`: the list sits in its own scroll box now, so a sibling selector cannot reach the keys). The short names are at most 5 letters, and keys do not clip them (Linux falls back to DejaVu, wider than Segoe UI).
- Scaling (`ui_common.h` `fitPictures`, every frame before `Update`, launcher and game): every length in a picture is in em, and the picture (class `fit`, `data-w`/`data-h` its size in em at 10dp) gets the font size that fits its parent's width and the height of the page it scrolls in, 0.75x to 1.5x, the width winning. So one layout serves a 854x480 window (the game's page is always 600dp tall, its width 800 to 1067dp by aspect) and a maximized launcher at 4K. The keyboard map's `data-fill` (its full height) makes it as tall as the page allows, so the key list scrolls under a keyboard that stays in view and shows whole where there is room. Pictures are centered (`margin: auto`).
- A binding that collides swaps with the other control (`logic.swapped`). Mouse values are the control (a, b, x, y, black, white, lt, rt).
- Capture: a keyboard callout shows "Press a key", a pad callout "Press a button (Esc cancels)". The game catches keys in `settings_menu.keyEvent` and pad buttons in `input.poll` (new presses only, so the A that opened the row is not caught, and the pad is ignored until the caught button is let go). The launcher gets them as commands from the window code.
- Saving a binding calls `input.rebind` (render thread), which rebuilds the tables from the `RECOMP_*` variables.

## Tested
- `zig build test`: defaults equal the old map, names round-trip, swap, reserved keys, reset, `pad.remap`.
- Game, by script (PostMessage, PrintWindow): F10 > Settings > Controls shows Reset and the Keyboard rows; Enter on Jump
  shows "Press a key or button (Esc cancels)"; X then saved `key_a = X` and swapped `key_b = Z`; Reset put both back.
- Launcher: after a caught key or pad button the rest of that frame's commands are dropped (`Ui.swallow`), else the
  Enter, Space or A that was caught also clicked the focused row and started capture again. Not run on screen.
- Pictures (both programs, PrintWindow): Keyboard tab labels fit; focus on a callout lights its key (X for Small attack; A and keypad 4 for Left stick left); a click then B bound Jump to B (Z blank); Reset; in game Left stick down to G (S blank, keypad 2 no longer walks). Controller tab: Kenney pad, B lights for Small attack, d-pad up for D-pad up.
- Windows launcher (PrintWindow, posted keys and clicks, a scratch install folder): six tabs; Controller tab picture, focus lights the button, Enter shows "Press a button (Esc cancels)", Esc cancels; A/B swapped in settings.ini shows B "Jump", A "Small attack"; the Controller Reset restores pad_* only. Keyboard tab: Enter then Enter bound Return to Spell and swapped Start to C without re-arming; Reset; mouse chip LT swapped left/middle.
- Game pause menu (2560x1440): the same picture and highlight; capture and Esc; Keyboard tab V on Small attack swapped Great attack to X; Reset.
- WSL (Ubuntu): `zig build test`, `zig build setup` (SDL launcher), `zig build` (game).
- Not run: a real pad (pad capture), the Steam Deck size.
