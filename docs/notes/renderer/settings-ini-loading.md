# settings.ini loading and the game's working directory

Area: renderer · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
How `settings.ini` is written by setup and read by the game into `RECOMP_<KEY>` environment settings, and where the game looks for `game\` and `logs\`.

## Where
- Host: `src/main.zig` `loadSettings`: each `key = value` line sets `RECOMP_<KEY>` unless the environment has it.
- Setup: `setup/main.zig` `loadSettings`: the launcher side; writes the file beside `otogi.exe`.
- Host: `src/main.zig`: working-directory check (`game\default.xbe`) before `game\`, `settings.ini` and `logs\` are read.

## Details
- The game reads `game\`, `settings.ini` and `logs\` from the working directory; when that has no
  `game\default.xbe` it switches to the exe's folder first (setup's Play starts it from elsewhere).
- Setup writes `settings.ini` beside otogi.exe: a header with the version and that version's CHANGELOG.md section,
  then the repo's `settings.ini` as the template (a comment per setting). Values already in the player's file are kept,
  unknown keys are carried over at the end. Settings: window, resolution, scale, widescreen, framerate, vsync, gfx, mist_depth, cam_invert, cam_invert_y, show_mouse,
  debug_menu, log.
- `settings.ini` (beside `game\`): each `key = value` line sets `RECOMP_<KEY>` unless the environment has it
  (`main.zig` `loadSettings`). The shipped file sets scale, widescreen, framerate, vsync and gfx.
- `RECOMP_VSYNC` (default on): `eglSwapInterval(1)`.

## Fix
Commit `f725e3a` (M5: settings.ini, vsync) added the loader:
```zig
/// settings.ini (beside game\): each `key = value` line sets RECOMP_<KEY>
/// unless the environment already has it. '#' and ';' start comments.
fn loadSettings(init: std.process.Init) void {
    const text = std.Io.Dir.cwd().readFileAlloc(init.io, "settings.ini", init.arena.allocator(), .limited(64 * 1024)) catch return;
    var lines = std.mem.tokenizeAny(u8, text, "\r\n");
    while (lines.next()) |raw| {
        const line = raw[0 .. std.mem.indexOfAny(u8, raw, "#;") orelse raw.len];
        const eq = std.mem.indexOfScalar(u8, line, '=') orelse continue;
```
The vsync default came in the same commit:
```zig
// The game paces itself by its vblank; RECOMP_VSYNC (default on, 0 = off)
// also waits for the monitor's, so frames do not tear.
const vsync = if (std.c.getenv("RECOMP_VSYNC")) |e| e[0] != '0' else true;
_ = gl.eglSwapInterval(dpy, @intFromBool(vsync));
```
