# RmlUi in the game: how the in-game menus are built and hosted

Area: ui · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
All in-game menus (F1 debug menu, F10 pause menu, metrics overlay) are RmlUi 6.3, drawn at the end of each shown frame by `src/ui.cpp`. The launcher uses the same library and theme.

## Where
- Host: `src/ui.cpp` hosts RmlUi; `setup/ui_common.h` holds what it shares with the launcher's `setup/window.cpp`.
- Host: `src/ui.zig` is the Zig side: embedded files, command queue for on* attributes, start-up.
- Build: `build.zig` `addRmlUi` builds RmlUi's core, FreeType, the SDL3 and GL3 backends and `src/ui.cpp`.

## Fix
Commit `8c3217b` (Move the game's menus to RmlUi; drop Dear ImGui; add a metrics overlay):
```zig
+    // The menus (F1 debug, F10 settings, the metrics overlay): RmlUi drawn
+    // RMLUI_PLATFORM_EMSCRIPTEN picks the renderer's GL ES 3 path (shaders, GLES3/gl3.h): only that file reads it.
+    addRmlUi(b, ui.root_module, &.{ "RmlUi_Platform_SDL.cpp", "RmlUi_Renderer_GL3.cpp" }, "src/ui.cpp", &.{ "-DRMLUI_SDL_VERSION_MAJOR=3", "-DRMLUI_PLATFORM_EMSCRIPTEN" });
+/// RmlUi with its Win32 platform and DX11 renderer.
+    addRmlUi(b, mod, &.{ "RmlUi_Platform_Win32.cpp", "RmlUi_Renderer_DX11.cpp" }, "setup/window.cpp", &.{});
+    mod.addCMacro("NDEBUG", ""); // else RmlUi asserts, and its GL renderer checks glGetError after each call
```

## Details
- Every menu in the game is RmlUi 6.3, the launcher's UI library (Dear ImGui is gone from the project). `build.zig` `addRmlUi` compiles RmlUi's core, FreeType and the given backends plus a host file; the game's copy is a static library `ui` (so its flags stay off the lifted C) with RmlUi's `RmlUi_Platform_SDL` (SDL3, `RMLUI_SDL_VERSION_MAJOR=3`) and `RmlUi_Renderer_GL3`. That renderer picks GL ES 3 (`#version 300 es` shaders, `GLES3/gl3.h`, no glad loader, no `GL_CLAMP_TO_BORDER`/`GL_FRAMEBUFFER_SRGB`) only for Emscripten or Android, so `-DRMLUI_PLATFORM_EMSCRIPTEN` is passed to the backend files alone; RmlUi's core reads that macro only in `LogDefault.cpp`. `NDEBUG` is defined, or the renderer calls `glGetError` after each step.
- `src/ui.cpp` hosts it (`setup/ui_common.h` is what it shares with the launcher's `setup/window.cpp`: the file interface and `ui_set`/`ui_attr`/`ui_class`/`ui_value`); `src/ui.zig` is its Zig side: the embedded files (`setup/ui/theme.rcss` and the Shippori font through anonymous imports, `src/ui/settings.rml`, `src/ui/debug.rml`), the command queue for on* attributes, start-up. Fonts: Segoe UI and Consolas from `%WINDIR%\Fonts`, as the launcher. RmlUi starts the first time a menu or the overlay is wanted; until then `debug_menu.draw` returns after a few compares.
- Two contexts: 0 the pause menu and metrics overlay (dp = window height / 600: 15 dp text is 27 px at 1080p, 36 at 1440p, 54 at 4K), 1 the debug menu (dp 1.25, growing past 1080p). Drawn at the end of `blitWindow`, on the render thread, into frame buffer 0 after the game frame (and its in-between blend), so shots include them and every shown frame has them, held ones too. `ui_frame` saves and restores the GL state the game expects (program, VAO, array buffer, texture and sampler on unit 0, active unit, unpack alignment) and binds sampler 0 to none: the game's samplers would otherwise filter the UI's textures. RmlUi's GL3 renderer draws into its own MSAA layer and blends it over the window; with only the overlay shown, context 0 is sized to the overlay's corner box (`ui.frame`), so that layer stays small. Cost on the dev PC (RX 6700 XT, 1440p): 0.06 ms CPU a frame for the overlay alone, 0.1 ms with the page open.
- `ui_set` skips markup equal to the last set on the same element; it keys on the element too, since markup set on a parent makes new, empty children (seen: the steppers' values vanished after the form was rebuilt).

## Open
- Nothing recorded here.
