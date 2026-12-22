# Pause menu settings rows: how settings.ini becomes the form, and how changes apply

Area: ui · Status: reference · Issues: none · Stages: none · Updated: 2026-12-21

## Summary
The settings rows are built from `settings.ini` by `setup/logic.zig`, shared with the launcher. A change rewrites its line, sets `RECOMP_<KEY>` and, for live keys, re-applies on the render thread.

## Where
- Shared: `setup/logic.zig` `entries`, `withValue`, `kindOf`, `formRml`, `formValues`, `formCommand`, the `known` table.
- Host: `src/settings_menu.zig` (writes the form, applies changes).
- Host: `src/debug_menu.zig` `holdFrame`; `src/input.zig` `poll` (Back+Start).
- Host: `src/gl_hle.zig` `applyVsync`, `applyWindow`, `tex_filter`; `src/cheats.zig` `scales_read`.

## Fix
Commit `8c3217b` (Move the game's menus to RmlUi; drop Dear ImGui; add a metrics overlay) moved the form into shared code:
```zig
+pub fn kindOf(e: Entry) @FieldType(Known, "kind") {
+pub fn formRml(w: *std.Io.Writer, es: []const Entry, modes: []const [12:0]u8, restart: bool) !void {
+pub fn formValues(es: []const Entry, modes: []const [12:0]u8, custom: bool) void {
+pub fn formCommand(es: []const Entry, cmd: []const u8, val: []const u8, buf: []u8) ?[2][]const u8 {
```

## Details
- Settings rows: the launcher's look (`setup/ui/theme.rcss`) and its rows: `logic.formRml` writes the form's markup (chips, toggles, steppers, text fields, the resolution chips with Custom), `logic.formValues` sets the values by id (so a change keeps the focus) and `logic.formCommand` turns a click into the key and value to save; the launcher's Settings page uses the same three. While the menu is open `debug_menu.holdFrame` holds the game (the debug menu's pause path), key presses go only to the menu and the guest pad reads neutral. Back+Start is detected in `input.poll` on the merged host pads; from the moment both are down until both are up the guest sees neither, so the combo does not also reach the game. Back does nothing visible in a stage (tested with `RECOMP_PAD_SCRIPT` in m000); Start is the game's own pause menu, so pressing Start well before Back can still open it under ours.
- Rows come from `settings.ini` through `setup/logic.zig` (`entries`, `withValue`, the `known` table with labels and choices, shared with the launcher; the game imports it as module `logic`). A key the table lacks shows as a toggle if its value is 0 or 1, else as a text field (`logic.kindOf`; the launcher too now), so new keys appear without code. A change rewrites only its line, `_putenv`s `RECOMP_<KEY>` and, for `known` entries marked `.live`, re-applies on the render thread: framerate (`frRate`), vsync (`applyVsync`), window/resolution (`applyWindow`, the Alt+Enter path), draw/fog distance (`cheats.scales_read`), metrics, texture_filter (`gl_hle.tex_filter`); cam_invert and show_mouse are read from the environment as used. The rest say "applies after restart". The menu shows the file's values: an environment variable that wins over the file is not shown.
- Scripted: `set <key> <value>` in `logs\cheat` saves and applies as the menu does.

## Open
- Nothing recorded here.
