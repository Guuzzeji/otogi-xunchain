# Settings page: settings.ini editing and the fullscreen resolution list

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
Settings reads settings.ini into entries with their help comments and rewrites only the changed line; the fullscreen resolution list comes from the primary display's modes.

## Where
- `setup/logic.zig` `withValue`, `setting`: the settings.ini parser and line rewriter.
- `setup/main.zig` `listModes`: `EnumDisplaySettingsW` modes list.

## Fix
Commit `3aa8c5c` (Turn setup into a launcher: play, settings, saves, updates (RmlUi)):
```zig
pub fn withValue(gpa: std.mem.Allocator, text: []const u8, key: []const u8, value: []const u8) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(gpa);
    const w = &out.writer;
    var found = false;
    var it = std.mem.splitScalar(u8, text, '\n');
    var first = true;
    while (it.next()) |raw| {
        if (!first) try w.writeByte('\n');
        first = false;
        const cr = std.mem.endsWith(u8, raw, "\r");
        if (setting(raw)) |kv| if (!found and std.mem.eql(u8, kv[0], key)) {
            found = true;
            try w.print("{s} = {s}{s}", .{ key, value, if (cr) "\r" else "" });
```

Commit `a9e597a` (Pick the fullscreen resolution from the monitor's modes, or Custom):
```zig
extern "user32" fn EnumDisplaySettingsW(device: ?[*:0]const u16, mode: u32, dm: *[220]u8) callconv(.winapi) i32;
```

## Details
Settings: `setup/logic.zig` reads `settings.ini` into entries (key, value, the `;` lines above it as help) and
rewrites one line on a change (`withValue`), keeping everything else. Known keys get chips, toggles or a stepper.
The fullscreen resolution lists the primary display's modes (`EnumDisplaySettingsW`, 1280x720 and up, largest
first, at most 10: the display the game changes), Desktop's (empty), and Custom, which shows a text field.
