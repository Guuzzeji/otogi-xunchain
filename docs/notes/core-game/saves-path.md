# Saves: where they are written and what was tested

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M4) · Updated: 2026-12-21

## Summary
Saves live under `%LOCALAPPDATA%\Otogi` through the toolkit's path init. Create, list (with thumbnail) and load were tested.

## Where
- Host: `src/main.zig` `main`: `xbox_path_init("game", save_dir)`; the toolkit maps the save drives (U:, T:, Z:) there.
- Commit: `c7def0e` (M4 (part): input, saves, attract movie, map meshes and fog).

## Fix
Commit `c7def0e` (M4 (part): input, saves, attract movie, map meshes and fog):
```diff
-    xbox_path_init("game", null); // D:\ -> game\, saves under SaveData\
+    // D:\ -> game\; saves (U:, T:, Z:) under %LOCALAPPDATA%\Otogi.
+    var save_buf: [512]u8 = undefined;
+    const save_dir = std.fmt.bufPrintSentinel(&save_buf, "{s}\\Otogi", .{std.mem.span(std.c.getenv("LOCALAPPDATA") orelse ".")}, 0) catch "SaveData";
+    xbox_path_init("game", save_dir);
```
Linux: `$XDG_DATA_HOME/Otogi`, else `~/.local/share/Otogi` (see `../linux/build-and-host.md`).

## Tested
- Create, list (with thumbnail) and load were tested.

## Details
- Saves: `xbox_path_init("game", "%LOCALAPPDATA%\Otogi")`. Create, list (with thumbnail) and load were tested.
