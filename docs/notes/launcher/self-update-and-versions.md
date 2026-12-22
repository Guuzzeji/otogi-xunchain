# Self-update and the version list (rebuild on switch)

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
Update fetches the newer launcher from GitHub releases and starts it with --rebuild, which reruns every step but extract; the version list switches to any release that ships the launcher asset, downgrades included.

## Where
- `setup/main.zig`: `OTOGI_RELEASES_URL`, the release reader thread, `--rebuild` handling.
- `setup/logic.zig` `newer`: version comparison.

## Fix
Commit `3aa8c5c` (Turn setup into a launcher: play, settings, saves, updates (RmlUi)):
```zig
    if (args.len == 3 and std.mem.eql(u8, args[1], "--rebuild")) {
...
        _ = try std.process.spawn(u.io, .{ .argv = &.{ p[0..n], "--rebuild", std.mem.sliceTo(&out_buf, 0) }, .stdin = .ignore, .stdout = .ignore, .stderr = .ignore });
```

## Details
Updates: a thread reads `api.github.com/repos/Guuzzeji/otogi-xunchain/releases` (`OTOGI_RELEASES_URL` overrides,
for tests). A release newer than `build_info.version` with an asset named `otogi-xunchain.exe` shows Update. It
downloads to `<exe>.new`, renames the running exe to `.old` (Windows allows renaming, not overwriting, a running
exe), moves the new one in, and starts it with `--rebuild <out>`: every stamp but `extract` is deleted and the build
runs. The disc check is skipped once `extract` is stamped, so no ISO is needed. `.old` is deleted on the next start.

The version list beside Play offers every release with that asset (older ones shipped only setup, so they are left
out) and switches the same way, downgrades too: the older launcher rebuilds its own source. Its XInput is read only
while the launcher is the foreground window, or A in the game would click the launcher's focused button.
