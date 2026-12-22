# RmlUi 6.3 (UI for the launcher and the game's menus)

Area: libraries · Status: reference · Issues: none
Stages: none (milestone M7, M8) · Updated: 2026-12-21

## Summary
RmlUi 6.3 (MIT) draws every menu: the launcher (`setup/`) and the game's F1 debug menu, F10 settings and metrics overlay.
It replaced Dear ImGui in both. Built from source by `zig c++`/`zig cc` (no CMake), with FreeType for fonts (freetype.md).

## Where
- Pin: `build.zig.zon` `.rmlui`: `https://github.com/mikke89/RmlUi/archive/refs/tags/6.3.tar.gz`, hash in the zon.
  Not lazy: every build fetches it (`../launcher/`).
- Build: `build.zig` `addRmlUi(b, mod, backends, host, flags)` (around line 153): compiles RmlUi `Source/Core` (walked at
  configure time) plus the named backends, and the host file. Defines: `RMLUI_STATIC_LIB`, `RMLUI_FONT_ENGINE_FREETYPE`,
  `NDEBUG`, `-DRMLUI_VERSION="6.3"`.
- Launcher backends: `RmlUi_Platform_Win32` + `RmlUi_Renderer_DX11` with `setup/window.cpp` (Windows); `RmlUi_Platform_SDL`
  + `RmlUi_Renderer_GL3` with `setup/window_sdl.cpp` (Linux).
- Game backends: `RmlUi_Platform_SDL` + `RmlUi_Renderer_GL3` with `src/ui.cpp` (the `ui` static library).
- Added: 3aa8c5c ("Turn setup into a launcher: ... (RmlUi)"). Dear ImGui removed in 8c3217b ("Move the game's menus to
  RmlUi; drop Dear ImGui; add a metrics overlay").
- Files that use it: `build.zig`, `build.zig.zon`, `src/ui.cpp`, `src/ui.zig`, `src/ui/*.rml`, `src/debug_menu.zig`,
  `src/settings_menu.zig`, `setup/window.cpp`, `setup/window_sdl.cpp`, `setup/ui_common.h`, `setup/logic.zig`,
  `setup/main.zig`, `setup/png.zig`, `setup/ui/*`.

## Details
- Why: the original roadmap "Decisions (user confirmed)" for M7: "RmlUi replaces Dear ImGui in it (compared against ImGui, WebView2,
  Tauri/Electron, Qt/Slint, Noesis/Ultralight: only ImGui and RmlUi can also draw inside the game later)". That
  "later" happened: the game's menus moved to RmlUi in 8c3217b, so one UI library and one theme serve both.
- License: MIT (`setup/assets/THIRD-PARTY-NOTICES.txt`; `build.zig.zon` comment).
- Gotchas:
  - `NDEBUG` is defined because "else RmlUi asserts, and its GL renderer checks glGetError after each call" (`build.zig`).
  - `-DRMLUI_PLATFORM_EMSCRIPTEN` is passed only to the backend files, to pick the GL ES 3 path in RmlUi's GL3 renderer;
    `RmlUi_Platform_SDL` needs `RMLUI_SDL_VERSION_MAJOR=3`.
  - On Linux RmlUi does not fall back for a missing font family (text is not drawn), so `ui.zig` maps Segoe UI and Consolas
    onto fontconfig's `sans-serif`, `sans-serif:bold` and `monospace` (`ui_font_as`).
  - A menu's `draw()` sets everything each frame; `ui_set` skips unchanged markup (`../launcher/`).
  - F1 debug menu cost: its graphs were 240 `div`s; ANGLE's D3D11 backend charges about 15 us to make one buffer
    and 17 us to draw it the first time (`../ui/debug-menu-cost.md`).
- Text fields apply on Enter (`linebreak` in RmlUi's change event; `ui.cpp`'s listener drops the rest).

## Open
- RmlUi's GLES3 branch in the GL3 renderer is used through the Emscripten define; keep that in mind on RmlUi upgrades.