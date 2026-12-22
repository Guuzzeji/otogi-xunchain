# Version number and build_info: how the version reaches the exes and the changelog

Area: toolchain · Status: fixed · Issues: none
Stages: none (milestone M6) · Updated: 2026-12-21

## Summary
The version lives in `build.zig.zon` and the short commit is read at build time; both are passed to the game and setup exes as the `build_info` module. Changelog entries go under `## [Unreleased]` as work lands.

## Where
- Host: `build.zig`: `info.addOption([]const u8, "version", @import("build.zig.zon").version)` and the commit capture; `mod.addOptions("build_info", info)`.
- Host: `build.zig.zon` `.version`; `CHANGELOG.md` `## [Unreleased]`.
- Consumers: game log first line, debug menu, `setup/logic.zig` (settings and versions), setup window title, `setup.log`.

## Fix
Commit `d460100` (Read the commit at build time, not at configure time):
```diff
-    info.addOption([]const u8, "commit", std.mem.trim(u8, b.run(&.{ "git", "rev-parse", "--short", "HEAD" }), " \r\n"));
+    // The commit, asked at build time: Zig caches the configure run, so a
+    // b.run here would keep an old HEAD. Modules @embedFile("commit.txt").
+    const rev = b.addSystemCommand(&.{ "git", "rev-parse", "--short", "HEAD" });
+    rev.has_side_effects = true;
+    const commit_txt = rev.captureStdOut(.{});
+    mod.addAnonymousImport("commit.txt", .{ .root_source_file = commit_txt });
+    setup_mod.addAnonymousImport("commit.txt", .{ .root_source_file = commit_txt });
```
The version option line was introduced with the M6 release (commit `fcdf8f2`, "M6: setup exe, in-game debug menu, v0.6.0").

## Details
- The version is `build.zig.zon`'s `.version` (semver; 0.6.0 = M6). `build.zig` passes it and the short commit to both
  exes as module `build_info`: the game log's first line, the debug menu, setup's window title and `setup.log`.
- `CHANGELOG.md` (Keep a Changelog): add entries under `## [Unreleased]` as work lands.

## Open
- Never edit `.version` or add a version section by hand; the release workflow does it (see `release-workflow.md`).
