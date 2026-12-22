# UI host: frameless window, RmlUi build, and the Zig-to-page bridge

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
The launcher window is Win32 + D3D11 with RmlUi drawing the pages; Zig drives the page by element id, and every on* attribute is a command queued until after the frame.

## Where
- `setup/window.cpp` `hitTest`: `WM_NCHITTEST` makes `#titlebar` draggable.
- `setup/main.zig`: `ui_set`, `ui_attr`, `ui_class`, `ui_value`, `ui_event`, `ui_file` callers.
- `setup/ui_common.h`: the extern declarations shared by the host and Zig.
- `build.zig`: `launcherModule`, `addRmlUi` (RmlUi and FreeType built by `zig c++`/`zig cc`).

## Fix
Commit `3aa8c5c` (Turn setup into a launcher: play, settings, saves, updates (RmlUi)):
```cpp
    case WM_NCHITTEST:
        return hitTest({(short)LOWORD(lp), (short)HIWORD(lp)});
```

## Details
Build: `launcherModule` in `build.zig` compiles RmlUi's `Source/Core` (walked at configure time), its
`RmlUi_Platform_Win32` and `RmlUi_Renderer_DX11` backends as they ship, and FreeType's default module set, all by
`zig c++`/`zig cc`, no CMake (`addRmlUi`, shared with the game's menus). The launcher step is skipped where
`commit.txt` exists (the player's copy of the source). RmlUi and FreeType were lazy packages while only the
launcher used them; the game needs them now, so every build fetches them. ~9.1 MB exe (ReleaseSmall, with
`source.zip`).

Host (`setup/window.cpp`): Win32 + D3D11 as before, frameless (`WM_NCCALCSIZE` returns 0, DWM frame margin of 1
keeps the shadow and rounded corners). `WM_NCHITTEST` makes `#titlebar` drag the window unless the point is over
something with `onclick`. Files: `ui_file` (Zig) serves `setup/ui/*` and `setup/assets/*` from the exe, else the
disk (Windows fonts). Images go through WIC, premultiplied (`GUID_WICPixelFormat32bppPRGBA`).

Zig drives the page by id: `ui_set` (inner markup, skipped when unchanged, so `draw()` sets everything every
frame), `ui_attr`, `ui_class`, `ui_value` (not while focused). Every `on*` attribute is a command:
`onclick="page" value="saves"` reaches `ui_event("page", "saves")`, queued and handled after the frame, because a
handler may replace the element RmlUi is still dispatching on. The settings form is built once from
`settings.ini` and values are applied by id, so a click keeps the controller's focus.
