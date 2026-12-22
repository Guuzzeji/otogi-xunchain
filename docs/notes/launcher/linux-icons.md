# Linux icons: MDL2 code points swapped for Unicode symbols

Area: launcher · Status: fixed · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
On Linux there is no Segoe MDL2 font, so each icon code point is swapped for a Unicode symbol by `icon_map`, in the markup at compile time and at run time; a test fails for a missing entry.

## Where
- `setup/logic.zig` `icon_map`, `icon_charset`, and the test that checks every icon has a line.
- `setup/main.zig`: `setRml`, which all runtime markup goes through.
- `setup/ui/launcher.rml`: the icon code points.
- `.claude/skills/ux-review`: screenshots every page on both systems for what the test cannot see.

## Fix
Commit `95c3b3b` (Show one Install step at a time; fix Linux icons; add a UX review skill):
```zig
pub const icon_map = [_][2][]const u8{
    .{ "&#xE921;", "&#x2500;" }, .{ "&#xE922;", "&#x25A1;" }, .{ "&#xE8BB;", "&#x2715;" }, // minimize, maximize, close
    .{ "&#xE768;", "&#x25B6;" }, .{ "&#xE896;", "&#x2193;" }, .{ "&#xE713;", "&#x2699;" }, // play, install, settings
    .{ "&#xE74E;", "&#x25A3;" }, .{ "&#xE789;", "&#x2605;" }, .{ "&#xE897;", "?" }, // saves, what's new, help
```

## Details
Icons on Linux: `logic.icon_map` swaps each MDL2 code point for a Unicode symbol, at compile time in
`launcher.rml` and at run time (`setRml`, which all of main.zig's markup goes through) in markup built in Zig.
Before, only `launcher.rml` was swapped, so the version button's arrow and the Saves rows' icons were boxes on
Linux. A test in `logic.zig` fails for an icon in `launcher.rml` or `main.zig` without a line in the map, or
whose symbol is not in `icon_charset` (what fontconfig is asked to cover). The `ux-review` skill
(`.claude/skills/ux-review`) screenshots every page and state on both systems for what a test cannot see.
