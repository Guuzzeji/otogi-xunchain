# Launcher overview: otogi-xunchain.exe (setup turned into the launcher)

Area: launcher · Status: reference · Issues: none
Stages: m006 · Updated: 2026-11-22

## Summary
The launcher is the old setup exe grown into the player-facing app: the same build pipeline plus Play, Settings, Saves, What's new and self-update pages, drawn with RmlUi.

## Where
- `setup/main.zig`: pages, build pipeline, self-update, the logic that drives the UI.
- `setup/window.cpp`: Win32 + D3D11 host, frameless window, XInput pad poll.
- `setup/logic.zig`: pure logic (settings, icon map, tests).
- `setup/ui/launcher.rml`, `setup/ui/theme.rcss`: the page markup and theme.
- `build.zig`: `launcherModule`, `addRmlUi`.

## Fix
Commit `3aa8c5c` (Turn setup into a launcher: play, settings, saves, updates (RmlUi)) introduced the launcher as a whole; the notes in this folder carry the code of each part.

## Details
Setup became the launcher, `otogi-xunchain.exe`: the same build pipeline (above) plus Play, Settings, Saves and
What's new pages and self-update. The UI moved from Dear ImGui to RmlUi 6.3 (MIT) with FreeType 2.14.3 for fonts.
The game's menus followed (see "Menus in game").
