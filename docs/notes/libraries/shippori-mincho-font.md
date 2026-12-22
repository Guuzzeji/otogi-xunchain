# Shippori Mincho B1 Bold (launcher and game heading font) and fontTools subsetting

Area: libraries · Status: reference · Issues: none
Stages: none (milestone M6, M7) · Updated: 2026-12-21

## Summary
The launcher and game use one bundled heading font, Shippori Mincho B1 Bold, subset with fontTools to keep the exe
small. Licence: SIL Open Font License 1.1.

## Where
- File: `setup/assets/ShipporiMinchoB1-Bold.ttf` (by FONTDASU, https://github.com/fontdasu/ShipporiMincho); licence text
  `setup/assets/OFL-ShipporiMinchoB1.txt`.
- Subset command (`setup/assets/README.md`):
  `python -m fontTools.subset ShipporiMinchoB1-Bold.ttf --unicodes="U+0020-007E,U+00A0-00FF,U+2014,U+2018-201D,U+2026,U+5FA1,U+4F3D" --layout-features='*'`
  (Latin-1 plus 御伽 in the subset).
- Embedded: `setup/main.zig` `@embedFile("assets/ShipporiMinchoB1-Bold.ttf")` and `ui_font(...)` ("also the fallback for
  御伽"); `build.zig` anonymous import `ShipporiMinchoB1-Bold.ttf` (line ~88) for the game; `src/ui.zig` loads it.
- Added: fcdf8f2 (M6, setup exe).
- Files that use it: `build.zig`, `setup/main.zig`, `setup/assets/README.md`, `src/ui.zig`.

## Details
- Why: not recorded. (the original roadmap M7 asks for "an OG Xbox green look over Otogi's art"; no source ties the font to that.)
- Subset size: "subset to 130 KB with fontTools" (`../launcher/`).
- Segoe UI and Consolas are the Windows UI fonts; Linux uses fontconfig instead (see mesa-and-system-libs-linux.md).
- Running the subset command needs Python with `fontTools` installed; it is not in the lifter's `.venv` (not recorded
  whether it is installed anywhere).

## Open
- The fontTools version used for the subset is not recorded.
