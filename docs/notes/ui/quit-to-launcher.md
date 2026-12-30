# Quit to launcher and Quit to desktop; single-instance launcher

Area: ui · Status: fixed · Issues: none · Stages: none · Updated: 2026-12-29

## Summary
"Quit to launcher" starts the launcher beside the game with the game's `RECOMP_*` variables removed, and a second launcher hands focus to the open one. Windows and Linux differ in how the child is started.

## Where
- Host: `src/host.zig` `startClean` (drops `RECOMP_*`; Linux `fork`, `setsid`, `execve`).
- Host: `src/settings_menu.zig` `quit`.
- Launcher: `setup/main.zig` `installSelf`, `win_other_instance` (`setup/window.cpp`, `setup/window_sdl.cpp`: named mutex on Windows, `flock` on Linux).
- Launcher: `pad()` in `setup/window_sdl.cpp` and `setup/window.cpp`: the controller, and what it ignores when the launcher comes back (2026-12-29 below).

## Fix
Commit `4e85be7` (Redo the pause menu for controllers; add quit buttons and texture filtering): the quit functions, see `pause-menu.md`.

Commit `682c45b` (Start the launcher on Linux in its own session, output to /dev/null):
```zig
+    // Its own session, and /dev/null for its output: not the game's otogi.log.
+    // The child calls only what is safe after fork in a threaded process.
+    const pid = fork();
+        _ = setsid();
+        const null_fd = open("/dev/null", 2); // O_RDWR
+        _ = execve(path.ptr, &argv, @ptrCast(env.items.ptr));
+extern "c" fn fork() c_int;
+extern "c" fn setsid() c_int;
+extern "c" fn execve(path: [*:0]const u8, argv: [*:null]const ?[*:0]const u8, envp: [*:null]const ?[*:0]const u8) c_int;
```

## Details
- Quit to desktop is `std.process.exit(0)`, as closing the window. Quit to launcher starts the launcher beside the game (the working directory; the launcher's `installSelf` puts `otogi-xunchain.exe` / `otogi-xunchain-linux-x86_64` there) with `host.startClean`, which drops every `RECOMP_*` variable: settings.ini put them in the game's environment, and the launcher would pass them to the next game, where they win over the file. On Linux it is `fork`, `setsid` and `execve` with stdin/out/err on /dev/null (posix_spawn would hand it the game's otogi.log as its output). The button is hidden when the file is missing (a dev build). The launcher is single-instance (`win_other_instance`): on Windows a named mutex, and a second one brings the first's window (class `OtogiLauncher`) forward and quits; on Linux an `flock` on `$XDG_RUNTIME_DIR/otogi-xunchain.lock` (close on exec, or the game would inherit it), and the second just quits (Wayland lets no app raise another's window). A start with arguments (an update's `--rebuild`, which overlaps the old launcher) always runs. Tested on Windows and in WSL: started from the game when none was open, and only the open one left when one was. Without `setsid` the launcher died with the game's session (seen in WSL when its `wsl.exe` ended).

## Tested
- Windows and WSL: started from the game with no launcher open, and with one open (only the open one left).

## Open
- Nothing recorded here.

## 2026-12-29: the launcher started the game again after a quit with a controller

### Symptom
Steam Deck, Game Mode, v0.15.0: the launcher starts the game and stays open behind it with Play focused. The player
opens the pause menu, picks Quit to launcher or Quit to desktop and confirms with A. The game exits at once, and
"sometimes" the launcher starts it again without another press.

### Cause
The launcher's `pad()` (`setup/window_sdl.cpp`, `setup/window.cpp`) turns a button that is down now and was not
down last time (`b & ~held`) into a press, and A clicks the focused element (`f->Click()`): Play. It skips the pad
while its window is not the active one, but took whatever was down in the first active frame as a new press:

- Linux (SDL): while not active the launcher reads events every 100 ms (`ui_frame`'s `frame_ns`), and SDL drops
  pad presses that arrive while no window of the app has the keyboard focus (SDL 3.4.2 `SDL_joystick.c`
  `SDL_SendJoystickButton`: `SDL_PrivateJoystickShouldIgnoreEvent`; `SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS` is
  off), so `held` stayed 0. The A that confirmed the quit is often still unread when the game's window goes: the
  next pump handles the focus-in first (`SDL_events.c` `SDL_PumpEventsInternal`: the video driver's events, then
  `SDL_UpdateJoysticks`), then reads the pad, and A arrives as down with the window active and `held == 0`. Read
  before the focus came back, the same press is dropped and never seen (evdev sends changes only): hence
  "sometimes".
- Windows (XInput): `ui_frame` did not call `pad()` at all while another window was in the foreground, so `held`
  was the state of the last active frame, and XInput gives the real state: an A still down when the launcher came
  forward was a press.
- At the start `held` was 0 on both, so a button held while a launcher opened (Quit to launcher with none open)
  was a press too.

### Fix
Both hosts ignore the pad until every button and direction they read is up, at the start and after the window was
not active. The Windows host now calls `pad()` every frame, so it sees the window lose the foreground.

Commit `989e947` (Fix the launcher starting the game again after a quit with a controller), `setup/window_sdl.cpp`:
```cpp
+    static bool wait = true; // at the start and after another window was active: until every button is up
-    if (!(SDL_GetWindowFlags(window) & SDL_WINDOW_INPUT_FOCUS)) return (void)(held = b);
+    if (!(SDL_GetWindowFlags(window) & SDL_WINDOW_INPUT_FOCUS)) return (void)(wait = true);
+    // A button still down from before (the A that quit the game) is not a press here.
+    if (wait && b) return;
+    wait = false;
```
`setup/window.cpp` has the same lines with `GetForegroundWindow() != hwnd`, and in `ui_frame`:
```cpp
-    if (GetForegroundWindow() == hwnd) pad();
+    pad(); // every frame: it has to see the window lose the foreground
```
`held` needs no update while waiting: the wait ends only with nothing down, and that frame sets `held = b` (0).

No grace period after the focus returns. The confirm view opens with "No" focused, so a quit is A, a direction, A,
and the game exits on that last A: the stray press is that one, and waiting for its release covers it exactly. A
tap that begins after the launcher is active cannot be told from a real press on Play, and a delay would be a
guess that also swallows real presses (in WSLg the focus came back about 1.1 s after the game's exit; a Deck's
time is not known).

### Tested
- Windows 11: `zig build setup`, `zig build test`. WSL2 (Ubuntu, SDL 3.4.2, x11 driver): `zig build setup
  -Dtarget=x86_64-linux-gnu.2.41 -Dcpu=baseline --search-prefix ~/pfx`, `zig build test`. All exit 0.
- WSL2, scripted ([testing-by-script.md](../launcher/testing-by-script.md), "Pad input by script"): a virtual SDL
  gamepad in the launcher, a stand-in `otogi` that shows a window for 3 s and exits, A tapped (60 ms down, 60 ms
  up) from the game's exit until the launcher has the focus again: real X11 focus changes and SDL's own dropping
  of presses. v0.15.0 (`ea735f0`): the game was started a second time in 5 of 5 runs, as the focus came back with
  A down 15 to 30 ms before. `989e947`: 0 of 5 with the same timing. (In one more run of each the focus never came back
  to the launcher; not counted.)
- WSL2, the same pad with the focus flag scripted too (A down in the frame the focus returns, a new tap 2 s later):
  `ea735f0` started the game 3 times (Play, the stray press, the new tap), `989e947` 2 times (Play, the new tap).
- Windows, scripted, one run each (a stand-in `XInput1_4.dll` beside the launcher, a stand-in `otogi.exe` with a
  window; the DLL puts the launcher in the foreground 60 ms after the game says it quits, with A held 300 ms):
  `ea735f0` started the game again as it came forward; `989e947` did not, and a new A 4.5 s later started it.
- Not tested: a real controller, a Steam Deck, Game Mode (gamescope does not run in the SteamOS VM), Wayland
  focus, the d-pad's held repeat and B by script (their lines did not change; `wait` is false while the launcher
  stays active).

### Open
- A player who is still tapping A after the launcher is active again presses Play: that is a real press here. Add
  a short ignore window after the focus returns only if a Deck still shows the relaunch.
- A key held across the change is not covered: Enter held past the keyboard's repeat delay when the launcher gets
  the focus arrives as key-down events, and `ui_frame` clicks on Enter without checking `e.key.repeat`. Not seen
  reported.
- A stick resting past the dead zone (16000) keeps the pad ignored after a focus change; before, it moved the
  focus on its own all the time.
