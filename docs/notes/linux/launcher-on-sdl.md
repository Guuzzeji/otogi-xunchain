# Launcher window and platform code on SDL3

Area: linux · Status: reference · Issues: PR #38 · Stages: m008 (launcher stage 2) · Updated: 2026-11-23

## Summary
`setup/window_sdl.cpp` is the Linux twin of `window.cpp`: the same C functions, on RmlUi's SDL3 platform and GL3
renderer in GL ES mode. The per-OS pieces (downloads, Stop, free space, system line, Play, self-update) live in `setup/main.zig`.

## Where
- `setup/window_sdl.cpp`: window, hit test, gamepads, file dialogs, `SDL_OpenURL`, display modes.
- `setup/main.zig`: `asset_name`, `swapIn` (self-update), `kill(-pgid)` for Stop, `statvfs` for free space.
- `setup/main.zig` `os()`: turns `\` into `/` at compile time.

## Fix
Commit `ae837d8` (Add the Linux launcher and release it beside the exe): the launcher window is created with
`SDL_HINT_VIDEO_FORCE_EGL`, so GL ES goes through EGL as in the game.
```cpp
SDL_SetHint(SDL_HINT_VIDEO_FORCE_EGL, "1"); // GL ES through EGL, as the game (src/gl_hle.zig)
```

## Details
- Launcher (stage 2, 2026-11-23): `setup/window_sdl.cpp` is `window.cpp`'s twin (same C functions) on RmlUi's SDL3 platform and GL3 renderer in GL ES mode, as the game's menus: borderless with `SDL_SetWindowHitTest` for the page's own title bar and edges, SDL gamepads for the pad controls, SDL's file dialogs (portal or zenity; the Browse buttons do nothing without one, the boxes take typed paths), `SDL_OpenURL` (xdg-open) for files and links, `SDL_GetFullscreenDisplayModes` for the resolution list. `setup/main.zig` writes paths with `\` and `os()` turns them to `/` at compile time. Per OS: the downloads (Zig's tar.xz, python-build-standalone 3.14.7 `install_only` tar.gz, Capstone's manylinux wheel into its `site-packages`; no `._pth`: `-m` from `xboxrecomp/` finds the toolkit), Stop (each tool in its own process group, `kill(-pgid)`, for Windows' job), free space (`statvfs` of the nearest existing folder), the system line (`/proc/sys/kernel/osrelease`, `/etc/os-release`, `/proc/cpuinfo`), Play (spawns `<out>/otogi` with the install folder as its working folder), self-update (asset `otogi-xunchain-linux-x86_64`, `\x7fELF` checked, made executable, `rename`). Step 1 fails at once if the SDL3, EGL or GL ES headers are missing, not after the lift. Not done: tools outlive a launcher closed mid-build (no PR_SET_PDEATHSIG); the game is not reaped (a zombie until the launcher exits).
