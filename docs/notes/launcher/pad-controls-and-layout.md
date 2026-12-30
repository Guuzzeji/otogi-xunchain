# Controller navigation (XInput) and the pad-first layout

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-29

## Summary
The launcher is driven by a pad (XInput on Windows, SDL on Linux): the sidebar is a list of rows, A opens a page, B goes back and from the list asks to quit; LB/RB switch pages or Settings tabs; the right stick scrolls the log or page around the focus.

## Where
- `setup/main.zig`: `ui_focus_in`, `Ui.focus`, `pad_seen`, the command handling in `ui_event`.
- `setup/window.cpp` `win_pad`, `pad` (the XInput poll, `XInputGetState(0, ...)`); `setup/window_sdl.cpp` `pad` (SDL gamepad).
- `setup/ui_common.h`: `ui_focus_in`, and the right stick: `scrollable`, `padScroll`, `ui_can_scroll`.
- `setup/ui/launcher.rml`: `#tabs`, `.item`, `#hints`, `#confirm`.
- `setup/ui/theme.rcss`: the list rows; `.logview, #log` (focusable logs).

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

## Right stick scrolls logs and pages (2026-12-29)

### Symptom
Reported from a Steam Deck (pad only): a log (Install > Log, Help & logs) could not be scrolled, nor a page whose
last control sits above content that runs off the bottom (Help: the log is below the last button). Only the first
screen of a 400-line log could be read.

### Cause
The pad had no scroll input. `pad()` in `setup/window_sdl.cpp` and `setup/window.cpp` read the d-pad and the left
stick and sent arrow keys, Tab and `Click()`; nothing read the right stick or called a scroll. RmlUi scrolls by
itself only to bring a newly focused element into view (`ScrollIntoView` in `ElementDocument`'s key handling), and
`.logview, #log` (`overflow: auto`) had no `tab-index`, so the focus could never go there. What's new worked only
because its cards are focusable (`.card.release`).

### Fix
- `setup/ui_common.h` `scrollable(c, dir)`: from the focused element upwards, the first element with `overflow-y`
  auto or scroll that has a whole pixel of room in that direction. So a focused log scrolls, and at its end the page
  (`#content`) does; on a button the page scrolls. `GetClosestScrollableContainer` was not used: it also returns an
  element that only scrolls sideways (a log is `white-space: pre`) and does not look at the direction.
- `padScroll(c, stick)`, called every frame from both `pad()`s after the buttons are read (so also when no button
  is down): dead zone 0.25, then linear up to 1500 dp a second, times the frame time (`GetElapsedTime`, at most
  0.1 s so the first frame after the window was in the background does not jump). `SetScrollTop` rounds to whole
  pixels, so the fraction is carried to the next frame. XInput's Y is up-positive, SDL's down-positive.
- `theme.rcss`: the logs are focusable like the release cards (`tab-index: auto; nav: vertical`, gold border on
  `:focus-visible`). Up and down leave a log as they leave a card; a log's markup is replaced on the element
  itself (`ui_set`), so it keeps the focus while it fills.
- `setup/main.zig` `drawHints`: "RS Scroll" in the hint bar while `ui_can_scroll()` (something around the focus
  has room either way); not in the list or in the quit question.
- The game's pause menu (`src/ui.cpp` `ui_pad`) was left alone: nothing in it needs scrolling without a focus move.

Commit `c3aedb2` (Scroll the launcher's logs and pages with the right stick):
```cpp
static Rml::Element* scrollable(Rml::Context* c, float dir) {
    for (Rml::Element* e = c->GetFocusElement(); e; e = e->GetParentNode()) {
        const auto o = e->GetComputedValues().overflow_y();
        if (o != Rml::Style::Overflow::Auto && o != Rml::Style::Overflow::Scroll) continue;
        const float top = e->GetScrollTop(), room = e->GetScrollHeight() - e->GetClientHeight() - top;
        if ((dir <= 0 && top >= 1) || (dir >= 0 && room >= 1)) return e; // whole pixels: SetScrollTop rounds
    }
    return nullptr;
}
static void padScroll(Rml::Context* c, float stick) {
    static double last;
    static float carry; // the part of a pixel not scrolled yet
    const double now = Rml::GetSystemInterface()->GetElapsedTime();
    const float dt = Rml::Math::Min(float(now - last), 0.1f), dead = 0.25f, push = Rml::Math::Absolute(stick); // 0.1: no jump after a pause
    last = now;
    Rml::Element* e = push > dead ? scrollable(c, stick) : nullptr;
    if (!e) return (void)(carry = 0);
    carry += (stick < 0 ? -1 : 1) * (push - dead) / (1 - dead) * 1500 * c->GetDensityIndependentPixelRatio() * dt;
    const float whole = Rml::Math::Round(carry);
    carry -= whole;
    if (whole != 0) e->SetScrollTop(e->GetScrollTop() + whole);
}
```
```cpp
    padScroll(context, SDL_GetGamepadAxis(gamepad, SDL_GAMEPAD_AXIS_RIGHTY) / 32768.f); // window_sdl.cpp
    padScroll(context, s.Gamepad.sThumbRY / -32768.f); // window.cpp
```
```css
	tab-index: auto; /* a pad can stop on a log: its right stick scrolls what has the focus */
	nav: vertical;
}
.logview:focus-visible, #log:focus-visible { border-color: #f2cd6e; }
```

### Tested
2026-12-29, PC with an AMD Radeon RX 6700 XT, from a scratch install folder (an empty `otogi`, a 600-line
`otogi.log`, a 300-line `setup.log`). No pad was plugged in, and XInput input cannot be injected, so each run used
a temporary hook that was removed before the commit:
- Linux, WSL2 Ubuntu (WSLg, `GALLIUM_DRIVER=d3d12`, 1280x860): a virtual SDL gamepad
  (`SDL_AttachVirtualJoystick`) driven by a script, so the real `pad()` ran. First pad focuses PLAY; B, d-pad to
  Help, A; right stick down scrolled `#content` from 0 to its end (121 px); d-pad down twice put the focus on
  `#help-log` (gold border); stick at 0.4 moved it 422 px in 1.4 s (300 dp/s), at 1.0 to its end (5366 px), up
  2112 px in 1.4 s (1500 dp/s). With the log at its end, 30 lines appended to `otogi.log` kept it at the end;
  scrolled up, it stayed where it was. D-pad up left the log for a button, down came back. The hints read "A
  Select, B Back, LB RB Pages, RS Scroll" on the page, without RS in the list and in the quit question.
  Install > Log: `#log` takes the focus and scrolls (2111 px in 1.4 s), up leaves it. `OTOGI_CONSOLE=1`
  (2560x1440, 1.8 px a dp): 3800 px in 1.4 s. In one run the window lost the input focus with the stick held:
  nothing scrolled until it had it again (`pad()` returns before the stick is read), as for the buttons.
- Linux, SteamOS 3.8.14 VM (KDE desktop, llvmpipe, `OTOGI_CONSOLE=1` at 1280x800, the same hook in a launcher
  built for glibc 2.41 baseline): Help's page scrolled to its end (130 px), the log took the focus and scrolled
  down (to 3327 px) and up (to 1200 px), d-pad up and down left it and came back, the hints as above.
- Windows: `padScroll` called each frame with a stick value set by F-keys posted to the window (no XInput read):
  the same page, log, chaining (window 600 dp tall: log to its end, then `#content` 361 to 367, its end), follow
  and hint results, on Help, Install > Log and Settings.
- `zig build setup` and `zig build test` (26 passed, 2 skipped) on Windows and in WSL; `OTOGI_UI_LOG` empty on
  both; the committed launcher started on both.

### Open
- Not tried with a real pad: the XInput line (`sThumbRY`, its sign) on Windows, and a Deck in Game Mode (the VM has
  no Vulkan, so no gamescope).
- A build was not run: that the Install log keeps following while it grows was checked on the Help log, which
  goes through the same `ui_set` "follow" code.
- The game (`zig build`) was not built: `src/ui.cpp` includes `ui_common.h` and gets the new functions unused.
- Long log lines still scroll sideways only with a mouse: the stick's left/right is not read.
- Seen while testing, not caused by this: a log opens at the top of its 400 lines, not at its end (it was so
  before the log had the focus or was scrolled; probably `ui_set` filling it while its page is hidden, not checked).
