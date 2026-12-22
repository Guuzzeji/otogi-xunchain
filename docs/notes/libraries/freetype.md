# FreeType 2.14.3 (font engine for RmlUi)

Area: libraries · Status: reference · Issues: none
Stages: none (milestone M7) · Updated: 2026-12-21

## Summary
FreeType 2.14.3 renders the fonts for RmlUi (`RMLUI_FONT_ENGINE_FREETYPE`). It is built from source by `zig cc` with
its default module set. Not a separate app dependency.

## Where
- Pin: `build.zig.zon` `.freetype`: `https://github.com/freetype/freetype/archive/refs/tags/VER-2-14-3.tar.gz`, hash in
  the zon. Not lazy.
- Build: `build.zig` `addRmlUi` (around line 161): `freetype_c` file list (line ~180, "FreeType with its default module
  list (include/freetype/config/ftmodule.h)"), flags `-std=c99 -Os -w`, root `ft.path("src")`.
- Added: 3aa8c5c ("Turn setup into a launcher ... (RmlUi)"), the launcher's UI commit.
- Files that use it: `build.zig`, `build.zig.zon`, and through RmlUi `src/ui.cpp`, `setup/window.cpp`,
  `setup/window_sdl.cpp`. Fonts: `setup/assets/ShipporiMinchoB1-Bold.ttf` (see shippori-mincho-font.md).

## Details
- Why: the original roadmap M7 "Decisions": "UI: RmlUi 6.3 + FreeType, built by `zig c++`". `../launcher/` notes: "RmlUi and FreeType were lazy
  packages while only the launcher used them; the game needs them now, so every build fetches them."
- License: FreeType License (FTL), with its notice in `setup/assets/THIRD-PARTY-NOTICES.txt`. README's License section
  carries the FreeType copyright line.
- Game and launcher both link it (`addRmlUi` is shared).

## Open
- Version upgrades are manual: change the zon URL and hash together.
