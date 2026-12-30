# Debug menu (F1): Render, Memory and Cheats tabs

Area: ui · Status: reference · Issues: #41 (frame drops, see debug-menu-cost.md) · Stages: none · Updated: 2026-12-30

## Summary
The F1 debug menu is an RmlUi window over the game with Render, Memory and Cheats tabs. Its frame cost is in `debug-menu-cost.md`; the cheat addresses are in `cheats-and-addresses.md`.

## Where
- Host: `src/debug_menu.zig` (tabs, graphs, `draw`, `event`, `sampleRates`, `holdFrame`).
- Host: `src/cheats.zig` (Cheats tab).
- Document: `src/ui/debug.rml` (the launcher's theme, smaller).
- Host: `src/ui.cpp` `ui_bars` (bar graphs as textures).

## Details
- `src/debug_menu.zig` and `src/cheats.zig`, document `src/ui/debug.rml` (the launcher's theme, smaller): a window over the game, dragged by its title bar (`<handle move_target="#document">`). `RECOMP_DEBUG_MENU=1` opens it at boot. Its position is not kept (ImGui kept it in `debug_menu.ini`; that file is no longer read).
- Render tab: renderer, settings, game/shown fps, guest work time per frame (from the end of one Swap to the start of the next) and the part in draw() as bar graphs (120 frames, 0 to 50 ms; `ui_bars` draws them into a 120x64 texture each, shown through `decorator: image(graph:<id>)`, which ui.cpp's `Renderer::LoadTexture` serves) and a count of frames over 33.3 ms, CPU and RAM, "Profile 3 s" (`logs\sample`), last frame's draws/clears/CopyRects/texture uploads (`gl_hle.last`), frustum tests by call site (fold-out), host cache sizes, pause and frame step (Swap shows the held frame until resumed), and the metrics overlay level (saved to settings.ini as the page does).
- Its tabs and the F10 page's both send the command `tab`, and `settings_menu.command` is asked first. It took any
  `tab`, known or not, so since the F10 page got tabs (commit `4e85be7`, v0.14.0) the Memory and Cheats tabs could not
  be opened. It now passes on names it does not know (`orelse return false`). Test: `test_debug_tabs_and_step`.
- Memory tab: hex view and u32 write at a guest VA (address and value in hex).
- Seen with it: in m005 the magic gauge draws on a white square (not looked into).

## Open
- The bullet above says `ui_bars` draws a 120x64 texture; `src/ui.cpp` now sets `graph_w = 256` and `graph_h = 64` (the texture is sized to the bar count, at most 256 wide).
