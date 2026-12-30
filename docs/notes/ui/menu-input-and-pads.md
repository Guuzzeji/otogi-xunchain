# Menu input: keyboard, mouse and pads in the RmlUi menus

Area: ui · Status: reference · Issues: none
Stages: none · Updated: 2026-12-30

## Summary
How F1, F10, the mouse, keys and the host pad drive the RmlUi menus, and how the game keeps those presses away from the guest.

## Where
- Host: `src/debug_menu.zig` `event` (F1 and mouse, keys while a text field has focus).
- Host: `src/input.zig` `poll` turns the merged host pads into `ui_pad` while a menu is open.
- Host: `src/ui.cpp` and `src/ui.zig` (`ui_pad`, `ui_typing`, `ui_focus_first`).
- Theme: `setup/ui/theme.rcss` (`nav: auto`).

## Details
- Input (`debug_menu.event`): F1 and F10 toggle. The pause menu takes every SDL event while open (key presses do not reach the game). The debug menu takes the mouse, and keys only while one of its text fields has the focus (`ui_typing`), so the game plays with it open and Enter does not click the last button. Pads: `input.poll` turns the merged host pads' d-pad/left stick, A, B, LB and RB into `ui_pad` while the menu is open (moves repeat; the first focuses the first control; A clicks; B, LB and RB go back to Zig). A move with nothing focused focuses the first control (keyboard too). Navigation is RmlUi's spatial `nav: auto` from the theme; on the page every control sits under its label at the left, so up/down go row by row (beside the label, the right-hand toggles were skipped).
- Text fields in the pause menu's settings apply on Enter (`linebreak` in RmlUi's change event; `ui.cpp`'s listener drops the others), so a half-typed resolution never switches the screen mode. The debug menu's apply as you type.

- RmlUi looks for the next control only inside the nearest box that scrolls (`FindNextNavigationElement`). The
  Keyboard tab's key list is such a box, so Down stopped at its last row and the mouse buttons and Reset could not be
  reached with arrows or a pad since v0.15.0. `kbMapRml` (`setup/logic.zig`) names the way out (`nav-down:
  #opt-mouse_left-a` on the last row) and `formRml` the way back (`nav-up: #kb-key_rs_right` on the first mouse row).
  The launcher's Settings uses the same rows. Any new box that scrolls inside a page needs the same.
- The Keyboard tab opened with its first row half hidden: `ui_focus_first` scrolled to it before `fitPictures` had
  sized the picture. It now fits the picture first (`src/ui.cpp`).

## Tested
2026-12-30: `tests/e2e/test_our_menus.py` walks all of F10's settings by arrows (640x480, 1280x800, 1920x1080) and by
pad (1280x800): every control is reached, shows its ring and is fully on screen. Both faults failed it before.

## Open
- The launcher shares the rows, not the test: its Keyboard tab was walked by hand (Down through the list and the mouse
  buttons to Reset, and up again), on Windows only.
- In the launcher, arrow keys do nothing right after a mouse click on a tab, until Tab or a pad selects something.
