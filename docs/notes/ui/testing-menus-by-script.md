# Testing the RmlUi menus by script (PostMessage, screenshots, Steam Deck size)

Area: ui · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
How to drive the game's menus from a script with the window in the background: key and mouse messages, screenshots, and the Steam Deck window size.

## Where
- Test helpers: `PostMessage` to the game window (WM_KEYDOWN/UP, WM_MOUSEMOVE, WM_LBUTTONDOWN/UP, WM_CHAR).
- Screenshots: `logs\drawlog` or `PrintWindow` on the game window.
- Pad scripts: `RECOMP_PAD_SCRIPT` (read in `src/manual.zig`).

## Details
- Testing by script, the window in the background: `PostMessage` WM_KEYDOWN/UP with the scan code in lParam (bits 16-23; arrows extended) reaches SDL and the menus; without a scan code SDL sees no arrow keys. Mouse: post WM_MOUSEMOVE, WM_LBUTTONDOWN and WM_LBUTTONUP back to back (SDL's mouse-leave for a pointer outside the window must come after them); a click right after a screenshot was sometimes lost. Typed characters (WM_CHAR from posted key downs) arrived only in some runs: text input needs keyboard focus. Screenshots: `logs\drawlog`, or `PrintWindow` with `PW_CLIENTONLY | PW_RENDERFULLCONTENT` (3) on the window, which also works in the background. Steam Deck size: `SetWindowPos` the window (`window = 0`) to a 1280x800 client area.

## Open
- Nothing recorded here.
