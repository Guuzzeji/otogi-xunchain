# Menu input: keyboard, mouse and pads in the RmlUi menus

Area: ui · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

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

## Open
- Nothing recorded here.
