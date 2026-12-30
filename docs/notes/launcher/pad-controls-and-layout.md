# Controller navigation (XInput) and the pad-first layout

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
The launcher is driven by an XInput pad: the sidebar is a list of rows, A opens a page, B goes back and from the list asks to quit; LB/RB switch pages or Settings tabs.

## Where
- `setup/main.zig`: `ui_focus_in`, `Ui.focus`, `pad_seen`, the command handling in `ui_event`.
- `setup/window.cpp` `win_pad` and the XInput poll (`XInputGetState(0, ...)`).
- `setup/ui/launcher.rml`: `#tabs`, `.item`, `#hints`, `#confirm`.
- `setup/ui/theme.rcss`: the list rows.

## Fix
Commit `0f29892` (Redo the launcher for controllers in the game's gold; add Quit):
```zig
extern fn ui_focus_in(id: [*:0]const u8, force: bool) void;
```

Commit `3aa8c5c` (Turn setup into a launcher: play, settings, saves, updates (RmlUi)):
```cpp
    if (XInputGetState(0, &s) != ERROR_SUCCESS) return;
```

## Details
Controller: XInput pad 0 polled each frame; d-pad/stick move focus (`nav: auto`, first press tabs to the first
control; arrow keys too), A clicks the focused element, B is "back", LB/RB switch pages. Enter/Space click a
focused button, Esc is "back" (out of a text field first).

Pad-first layout (2026-12-21, after the pause menu): the sidebar is the pause menu's list of big rows (`.item`,
`nav: vertical`, now in `theme.rcss` with `#tabs` and `#hints`) with Quit at the bottom. Two levels: A on a row opens
the page and focuses its first control (`ui_focus_in` in `ui_common.h`, not a text field: that would start
typing); B goes from a page back to its row, and from the list asks to quit (`#confirm`, "No" focused, `nav-up`/
`nav-down` kept inside it). A mouse click focuses without `:focus-visible` (RmlUi's `Context` mouse path), so
`ui_focus_in` moves the focus only when the focus was the pad's or the keyboard's, and a click on a row leaves it.
LB/RB inside Settings step its tabs (`logic.cycle`, `logic.tabOf`, as the pause menu), else the pages. Commands are
handled before `draw()` shows the page, so focus moves wait for the end of `draw()` (`Ui.focus`). The hint bar
shows while `win_pad()` (Windows: XInput pad 0; Linux: an SDL gamepad); the first pad seen focuses the page.
At the start and after another window was active, `pad()` ignores the pad until every button is up
(`../ui/quit-to-launcher.md`, 2026-12-29): the A that quit the game must not press Play.
Quit during a build calls `stopBuild` first: on Linux the tools would outlive the launcher.
