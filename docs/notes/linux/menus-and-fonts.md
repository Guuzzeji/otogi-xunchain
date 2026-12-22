# RmlUi menus and fonts on Linux (ui_font_as, fontconfig)

Area: linux · Status: fixed · Issues: PR #38 · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
Segoe UI and Consolas do not exist on Linux, and RmlUi does not fall back for a missing family, so text was not drawn.
The UI loads fontconfig's fonts under those family names instead.

## Symptom
Menu text was not drawn on Linux (no fallback for the missing Segoe UI / Consolas families).

## Where
- `src/ui.zig`: `ui_font_as` extern and the call that loads fontconfig's fonts (`host.fcMatch`).
- `setup/ui_common.h` `ui_font_as`: the C side, RmlUi font loading under the given family name.
- `src/host.zig` `fcMatch`: runs `fc-match` for a pattern.
- `src/settings_menu.zig`: sets the environment through `host.setEnv`.

## Fix
Commit `ae837d8` (Add the Linux launcher and release it beside the exe): the launcher loads the fontconfig matches
under the Windows family names.
```zig
extern fn ui_font_as(path: [*:0]const u8, family: [*:0]const u8, bold: bool) bool;
...
_ = ui_font_as(host.fcMatch(q[0], &p) orelse continue, q[1], q[2]);
```

## Details
- Menus (RmlUi, src/ui.cpp): the same SDL3 + GL3 (GL ES mode) backends on Mesa; the `ui` library links SDL3 and GLESv2 on Linux only for their headers. Segoe UI and Consolas do not exist there and RmlUi does not fall back for a missing family (text is not drawn), so `ui.zig` loads fontconfig's `sans-serif`, `sans-serif:bold` and `monospace` (`fc-match`) under those names (`ui_font_as`, setup/ui_common.h). `settings_menu` sets the environment through `host.setEnv`, where an empty value removes it, as `_putenv` does.
