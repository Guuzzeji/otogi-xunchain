# Launcher art and fonts on Linux (PNG, fontconfig, icons)

Area: linux · Status: reference · Issues: PR #38 · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
The launcher art is PNG on both OSes, because Linux has no JPEG decoder without a library. `setup/png.zig` decodes it.
Icons are drawn from Unicode symbols on Linux.

## Where
- `setup/png.zig` `decode`: 8-bit RGB/RGBA PNG decoder (tested against System.Drawing's pixels).
- `setup/assets/art/raikoh.png`, `setup/assets/art/title.png`: the art, now PNG.
- `setup/main.zig` `icons()`, `setup/logic.zig` `icon_map`: the MDL2 icon swap on Linux.

## Fix
Commit `ae837d8` (Add the Linux launcher and release it beside the exe): new `setup/png.zig` (104 lines) and
the PNG art files, added with the Linux launcher. No code excerpt kept here; read `png.zig` directly.

## Details
- Launcher look on Linux: the art is PNG now on both (JPEG has no decoder on Linux without a library, and SDL only reads PNG from 3.4): `setup/png.zig` decodes 8-bit RGB/RGBA, tested against System.Drawing's pixels. Fonts as in the game (fontconfig under Segoe UI and Consolas); the Segoe MDL2 icons become Unicode symbols at compile time (`icons()`, `icon_map`), drawn by whatever font fontconfig finds with all of them (`:charset=`; DejaVu Sans).
