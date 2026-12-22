# SDL3 (window, events, gamepads, Linux audio)

Area: libraries · Status: reference · Issues: none
Stages: M8, launcher · Updated: 2026-12-21

## Summary
SDL 3 owns the game's window, its events, keyboard and gamepads (and on Linux, audio and the GL ES context). It is pinned
on Windows and comes from the system on Linux.

## Where
- Pin (Windows): `build.zig.zon` `.sdl`: `https://github.com/libsdl-org/SDL/releases/download/release-3.4.20/SDL3-devel-3.4.20-mingw.zip`,
  `.lazy = true`, hash in the zon. Used as `x86_64-w64-mingw32` headers, `lib/libSDL3.dll.a`, and `bin/SDL3.dll` copied
  beside the exe (`build.zig` around lines 59-71).
- Linux: `build.zig` links system `SDL3`, `EGL`, `GLESv2`, `m` (game, line ~79) and `SDL3`, `GLESv2` (launcher, ~145).
  Headers still come from the mingw zip.
- C side: `src/sdl.h` is translated with `b.addTranslateC` into the `sdl` module.
- Files that use it: `build.zig`, `src/sdl.h`, `src/input.zig`, `src/host.zig`, `src/gl_hle.zig`, `src/ui.zig`,
  `src/ui.cpp`, `src/debug_menu.zig`, `src/settings_menu.zig`, `src/apu_sdl3.c`, `src/linux_stubs.c`, `setup/main.zig`,
  `setup/png.zig`, `setup/ui_common.h`, `setup/window_sdl.cpp`.

## Details
- Why: commit `fa4dbca` ("Move the window and input to SDL3; make the keyboard work"): "SDL3 is the window, its events
  and the pads. ANGLE still draws and XAudio2 still plays. Every host pad plays the guest pad, so PlayStation and Switch
  pads work, hot-plug works, and the XInput slot no longer matters." Key events map SDL scancodes to Windows key codes
  (issue #8).
- Linux audio: `src/apu_sdl3.c` is xboxrecomp's POSIX backend for `apu/apu_xaudio2.h` on an SDL3 audio stream; Windows
  keeps `apu_xaudio2.c` (file comment). See xaudio2.md.
- README requires "SDL 3.2 or newer" on Linux.
- Gotchas (`../core-game/sdl3-host-layer.md`): SDL relative mouse mode holds the pointer while no menu is open (`input.poll`). The
  window is made without SDL's GL flag and EGL gets its HWND from `SDL_PROP_WINDOW_WIN32_HWND_POINTER`. `SDL_SetMainReady`
  is called by the render thread; "that is fine on Windows and not on macOS". Fullscreen: no mode = borderless; a mode
  = exclusive, which SDL minimizes on focus loss.
- Linux GL ES context: `SDL_WINDOW_OPENGL` with `SDL_HINT_VIDEO_FORCE_EGL` so the shader cache can hook the EGL display
  (`../linux/`).

## Open
- macOS is not a target; SDL's main-thread rule is noted above as a known gap for that platform only.
