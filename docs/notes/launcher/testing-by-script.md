# Testing the launcher by script without stealing focus

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
PrintWindow captures the launcher even when another window covers it, and clicks are posted as mouse messages so the real cursor is not moved.

## Where
- `setup/window.cpp`: the window the captures and posted messages target.
- Related: the `vm-testing` skill (`.claude/skills/vm-testing`) for the VM side.

## Details
Testing by script without stealing focus: `PrintWindow(hwnd, dc, PW_CLIENTONLY | PW_RENDERFULLCONTENT)` captures
the window even when covered; clicks are posted `WM_MOUSEMOVE` + `WM_LBUTTONDOWN` + `WM_LBUTTONUP` in one go (with a
pause between, RmlUi's `TrackMouseEvent` sees the real cursor outside and drops the hover).

## Pad input by script
No driver is needed to press pad buttons in the launcher (2026-12-29, for `../ui/quit-to-launcher.md`). Both ways
were scratch files, not in the repo; each is about 100 lines of C built with `zig cc`.

- Linux (`setup/window_sdl.cpp`): an `LD_PRELOAD` library that wraps `SDL_PollEvent`. On the first call it makes a
  virtual gamepad (`SDL_AttachVirtualJoystick` with `type = SDL_JOYSTICK_TYPE_GAMEPAD`, `naxes =
  SDL_GAMEPAD_AXIS_COUNT`, `nbuttons = SDL_GAMEPAD_BUTTON_COUNT`, then `SDL_OpenJoystick`); the launcher opens it as
  any pad. A thread or the wrapper presses buttons with `SDL_SetJoystickVirtualButton` on a timeline. Wrapping
  `SDL_GetWindowFlags` logs (or fakes) `SDL_WINDOW_INPUT_FOCUS`. SDL drops presses while no window has the focus:
  for a faked focus set `SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS=1`. Check `program_invocation_short_name`, or the
  game the launcher starts loads the library too.
- Windows (`setup/window.cpp`): a DLL named `XInput1_4.dll` beside `otogi-xunchain.exe` that exports
  `XInputGetState` and returns a scripted state for pad 0 (the launcher imports nothing else from it, and calls it
  every frame through `win_pad`). A launcher started from a script is not given the foreground, and `pad()` acts
  only in the foreground: the DLL takes it with `AttachThreadInput` to the foreground thread and
  `SetForegroundWindow`. This does steal the focus.
- A stand-in game is any program named `otogi` / `otogi.exe` beside the launcher: the launcher then shows Play and
  starts it. One that appends a line to a file counts the starts.
- The launcher is single-instance: on Linux give each test its own `XDG_RUNTIME_DIR` (with `WAYLAND_DISPLAY` as a
  full path) so two tests do not shut each other out; on Windows only one can run. `OTOGI_RELEASES_URL` set to a
  dead address keeps the update check off the network.
