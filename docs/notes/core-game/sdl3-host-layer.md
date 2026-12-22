# SDL3 host layer: window, input.zig, fullscreen and keyboard capture

Area: core-game · Status: fixed · Issues: #8 · Stages: none (milestone M4) · Updated: 2026-12-21

## Summary
SDL3 owns the window, its events and the pads, and nothing else; ANGLE still draws and XAudio2 still plays. `src/input.zig` replaces the toolkit's XInput device and exports the same five `xbox_Input*` functions.

## Where
- Host: `src/input.zig` (replaces `xboxrecomp` `input/xinput_device.c`, left out of the build); `src/main.zig` (sets `RECOMP_KEYBOARD`, `xbox_InputKeySet`); `src/input.zig` (`rebind`, key events).
- Commit: `fa4dbca` (Move the window and input to SDL3; make the keyboard work).
- Prebuilt `SDL3.dll` pinned in `build.zig.zon`.

## Fix
Commit `fa4dbca` (Move the window and input to SDL3; make the keyboard work):
```zig
extern fn SDL_SetMainReady() void; // SDL_main.h, which also renames main
_ = sdl.SDL_SetWindowFullscreenMode(window, if (on and window_mode == 2 and fullMode(&mode)) &mode else null);
SDL_SetMainReady();
sdl.SDL_EVENT_KEY_DOWN, sdl.SDL_EVENT_KEY_UP => { ... key_vk[scancode] ... xbox_InputKeySet(key_vk[sc], down) }, // the table is settings.ini key_* (control-rebinding.md)
```

## Details
- SDL3 is the window, its events and the pads; nothing else. ANGLE still draws (the window is made without SDL's GL
  flag and EGL gets its HWND from `SDL_PROP_WINDOW_WIN32_HWND_POINTER`), XAudio2 still plays. The prebuilt
  `SDL3.dll` is pinned in `build.zig.zon` like ANGLE. All SDL calls are on the render thread, which calls
  `SDL_SetMainReady` itself; that is fine on Windows and not on macOS.
  - `src/input.zig` replaces the toolkit's `input/xinput_device.c` (left out of the build, not edited) and exports
    the same five `xbox_Input*` functions, so `usb_gamepad_report` is unchanged. Before this the pad was XInput
    slot 0 only, and the keyboard was dead: nothing called `xbox_InputKeySet` and `RECOMP_KEYBOARD` was never set
    (issue #8). Now `main.zig` sets it, and key events map SDL scancodes to the Windows key codes of the
    toolkit's key map.
  - Fullscreen is `SDL_SetWindowFullscreenMode`: no mode = borderless, a mode (the desktop's or
    `RECOMP_RESOLUTION`) = exclusive, which SDL minimizes on focus loss. `fr_step` is recomputed when the window
    changes monitor or the monitor changes mode, and takes fractional rates (59.94).
  - While the debug menu wants the keyboard, key presses stay out of the game; releases always go through.
