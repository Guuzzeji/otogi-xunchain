# Launcher segfault after unsetenv on Steam Deck (environ copy)

Area: linux · Status: fixed · Issues: #49 (PR #50) · Stages: none (milestone M8) · Updated: 2026-12-20

## Summary
On Linux the launcher segfaulted on the Steam Deck right after `> zig build --fetch`. glibc's `unsetenv` shifted the
startup `envp` array that Zig's std still reads. `host.ownEnviron` gives libc its own copy first.

## Symptom
A segfault in the launcher's spawn code on the Steam Deck, right after the `zig build --fetch` log line (crash stack in Details).

## Where
- `src/host.zig` `ownEnviron`: called first in both mains.
- `setup/main.zig` `pipeline`: `ZIG_GLOBAL_CACHE_DIR` now set through `env_map`.

## Cause
Two environment snapshots disagree: libc's `unsetenv` edits the array std still reads. (Details has the source wording.)

## Fix
Commit `ab8415b` (Fix Linux launcher crash at "Download Zig and libraries" on KDE): libc gets its own heap copy of the
environment, and the build's environment is passed through std's environ map.
```zig
/// Linux: call first in main. std's Io keeps the startup envp array, with its
/// length, for every spawn and stderr print; libc's unsetenv shifts that same
/// array in place, and SDL3 on Wayland unsets XDG_ACTIVATION_TOKEN (set when
/// KDE starts an app, as on the Steam Deck). Std then reads a NULL entry and
/// segfaults (issue 49). libc gets its own copy to edit.
pub fn ownEnviron(gpa: std.mem.Allocator) void {
    if (!windows) std.c.environ = (gpa.dupeSentinel(?[*:0]u8, std.mem.span(std.c.environ), null) catch return).ptr;
}
```
```zig
-    host.setEnv("ZIG_GLOBAL_CACHE_DIR", (std.fmt.allocPrintSentinel(c.gpa, os("{s}\\zig-cache"), .{c.work}, 0) catch unreachable).ptr);
+    try env_map.put("ZIG_GLOBAL_CACHE_DIR", c.path("{s}\\zig-cache", .{c.work}));
```

## Details
- Environment (issue #49, 2026-12-20): the 0.13.1 launcher segfaulted on the Steam Deck (desktop mode) right after logging `> zig build --fetch`. Crash stack, mapped from the stripped asset by matching bytes against an unstripped rebuild: `worker` > `pipeline` > `Ctx.run` > `std.process.spawn` > `Io.Threaded.spawnPosix` > `Environ.createPosixBlock` > `strlen`. With libc linked, std keeps the startup `envp` array and its length (`start.zig`) for every spawn and for the stderr scan (`NO_COLOR`, so `std.debug.print` too). glibc's `unsetenv` shifts that same array in place; SDL3's `Wayland_ShowWindow` unsets `XDG_ACTIVATION_TOKEN` when the compositor has `xdg_activation_v1` (KWin does and sets the token when it starts an app; WSLg's Weston has neither, so WSL never saw it). Std then reads a NULL entry. `host.ownEnviron`, first in both mains, hands libc a heap copy of the array to edit. Second effect of the same snapshot: `setenv("ZIG_GLOBAL_CACHE_DIR")` never reached the build's tools on Linux (they used `~/.cache/zig`); it now goes in `init.environ_map`, passed to every `Ctx.run`. Reproduced in WSLg with an `LD_PRELOAD` shim that `unsetenv`s the token after `SDL_CreateWindow`.
