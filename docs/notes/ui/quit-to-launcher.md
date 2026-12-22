# Quit to launcher and Quit to desktop; single-instance launcher

Area: ui · Status: fixed · Issues: none · Stages: none · Updated: 2026-12-21

## Summary
"Quit to launcher" starts the launcher beside the game with the game's `RECOMP_*` variables removed, and a second launcher hands focus to the open one. Windows and Linux differ in how the child is started.

## Where
- Host: `src/host.zig` `startClean` (drops `RECOMP_*`; Linux `fork`, `setsid`, `execve`).
- Host: `src/settings_menu.zig` `quit`.
- Launcher: `setup/main.zig` `installSelf`, `win_other_instance` (`setup/window.cpp`, `setup/window_sdl.cpp`: named mutex on Windows, `flock` on Linux).

## Fix
Commit `4e85be7` (Redo the pause menu for controllers; add quit buttons and texture filtering): the quit functions, see `pause-menu.md`.

Commit `682c45b` (Start the launcher on Linux in its own session, output to /dev/null):
```zig
+    // Its own session, and /dev/null for its output: not the game's otogi.log.
+    // The child calls only what is safe after fork in a threaded process.
+    const pid = fork();
+        _ = setsid();
+        const null_fd = open("/dev/null", 2); // O_RDWR
+        _ = execve(path.ptr, &argv, @ptrCast(env.items.ptr));
+extern "c" fn fork() c_int;
+extern "c" fn setsid() c_int;
+extern "c" fn execve(path: [*:0]const u8, argv: [*:null]const ?[*:0]const u8, envp: [*:null]const ?[*:0]const u8) c_int;
```

## Details
- Quit to desktop is `std.process.exit(0)`, as closing the window. Quit to launcher starts the launcher beside the game (the working directory; the launcher's `installSelf` puts `otogi-xunchain.exe` / `otogi-xunchain-linux-x86_64` there) with `host.startClean`, which drops every `RECOMP_*` variable: settings.ini put them in the game's environment, and the launcher would pass them to the next game, where they win over the file. On Linux it is `fork`, `setsid` and `execve` with stdin/out/err on /dev/null (posix_spawn would hand it the game's otogi.log as its output). The button is hidden when the file is missing (a dev build). The launcher is single-instance (`win_other_instance`): on Windows a named mutex, and a second one brings the first's window (class `OtogiLauncher`) forward and quits; on Linux an `flock` on `$XDG_RUNTIME_DIR/otogi-xunchain.lock` (close on exec, or the game would inherit it), and the second just quits (Wayland lets no app raise another's window). A start with arguments (an update's `--rebuild`, which overlaps the old launcher) always runs. Tested on Windows and in WSL: started from the game when none was open, and only the open one left when one was. Without `setsid` the launcher died with the game's session (seen in WSL when its `wsl.exe` ended).

## Tested
- Windows and WSL: started from the game with no launcher open, and with one open (only the open one left).

## Open
- Nothing recorded here.
