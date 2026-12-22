# Launcher build pipeline: steps, stamps, tools and zig build

Area: launcher · Status: reference · Issues: none
Stages: m006 · Updated: 2026-11-01

## Summary
The build runs fixed steps (check ISO, extract, unpack, download, lift, zig build), each stamped in `<out>\build\.stamps` so a rerun resumes at the first step that has not run.

## Where
- `setup/main.zig`: the step list, stamps, tool runner (`c.run`), `ZIG_GLOBAL_CACHE_DIR`, `--prefix` build call.
- `build.zig`: the game and launcher targets the build step invokes.
- `src/xiso.zig`: reads the ISO's `default.xbe`.

## Fix
Commit `fcdf8f2` (M6: setup exe, in-game debug menu, v0.6.0):
```zig
        const jobs: []const u8 = if (ram_gb != 0 and ram_gb < 16) "-j1" else "-j4";
        // Zig's cache (packages too) stays in the build folder; zig build has
        // no flag for it, the child inherits this.
        _ = SetEnvironmentVariableA("ZIG_GLOBAL_CACHE_DIR", (std.fmt.allocPrintSentinel(c.gpa, "{s}\\zig-cache", .{c.work}, 0) catch unreachable).ptr);
        try c.run(c.work, &.{ zig, "build", jobs, "--prefix", c.out, "--prefix-exe-dir", "." });
```

Later, `ab8415b` (Fix Linux launcher crash at "Download Zig and libraries" on KDE) gave libc its own copy of the environment and passed `ZIG_GLOBAL_CACHE_DIR` to the build through std's environ map.

## Tested
Run on this machine (2026-11-01): full pipeline ~7 min (compile alone ~2.5 min with an empty cache); the lifted C matched `src/recomp/gen` exactly; the built
`<out>\otogi.exe` boots to the title. Not yet run on a clean VM (the M6 exit check).

## Details
`zig build setup` makes `zig-out\bin\otogi-xunchain-setup.exe` (~4 MB, ReleaseSmall). It embeds `git archive HEAD` as a
zip, so commit first. GUI: Win32 + D3D11 (`setup/window.cpp`, after ImGui's example), UI and pipeline in
`setup/main.zig`. `otogi-xunchain-setup.exe <iso> <out>` starts at once (for tests).

Steps, stamped in `<out>\build\.stamps` (a step that runs reruns every later one): check `default.xbe` in the
ISO (`src/xiso.zig`), extract to `<out>\game`, unpack the source to `<out>\build`, download Zig 0.17.0, Python
3.14.7 embeddable and the Capstone 5.0.9 wheel (SHA-256 pinned in `setup/main.zig`, kept in
`<out>\build\downloads`), lift (xbe_parser, disasm, func_id, abi_analysis, recomp), `zig build --prefix <out>
--prefix-exe-dir .` (`-j1` under 16 GB of RAM), copy `settings.ini` unless the player has one.

Embeddable Python takes its sys.path from `python314._pth`; setup writes the site-packages and toolkit paths there.

Tool output: stdout and stderr are `.pipe`s, drained by two threads into `<out>\setup.log`. Passing the log as
`.file` does not work: Zig 0.17's Windows spawn reopens a `.file` handle by name, so the tool writes from offset 0 over
the log (and an anonymous pipe fails to reopen with `NoDevice`).

Zig's cache goes to `<out>\build\zig-cache` through `ZIG_GLOBAL_CACHE_DIR`; 0.17's `zig build` has no
`--global-cache-dir`.

Zig caches the configure step: after `src/recomp/gen` appears, a `zig build` that configured without it still
links none of it (undefined `recomp_lookup`...). Changing an option (`-Doptimize=ReleaseFast`) reconfigures.
