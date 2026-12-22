# Pause menu (F10 / Back+Start): Main, Settings and Confirm views

Area: ui · Status: reference · Issues: #10 (was the settings page) · Stages: m000 · Updated: 2026-12-21

## Summary
F10 or Back+Start opens a controller-friendly pause panel over the held game frame with Resume, Settings, Quit to launcher and Quit to desktop. Settings are split into tabs; the rows and their values are in `pause-menu-settings-rows.md`, the quit paths in `quit-to-launcher.md`.

## Where
- Host: `src/settings_menu.zig` (views, focus, `quit`, `ui_focus`, `ui_focus_first`).
- Document: `src/ui/settings.rml`.
- Host: `src/ui.cpp` `FocusHelp` (copies the focused row's help into `#desc`).
- Shared logic: `setup/logic.zig` (`Known.tab`, `tabOf`).

## Fix
Commit `4e85be7` (Redo the pause menu for controllers; add quit buttons and texture filtering):
```zig
+//! The pause menu (F10, or Back+Start on a pad): Resume, Settings, Quit to
+//! launcher, Quit to desktop, sized for a pad and a handheld's screen.
+    } else if (eql(u8, cmd, "quit-ask")) {
+    } else if (eql(u8, cmd, "quit")) {
+        quit();
+var to_launcher = false; // what the quit question is about
+            ui.set("ask", "Quit to {s}?<span class=\"small\">Progress since your last save is lost.</span>", .{if (to_launcher) "the launcher" else "the desktop"});
+/// Quit to the desktop, or start the launcher first. A launcher already open
+fn quit() void {
+    if (to_launcher and !host.startClean(launcher)) {
+    std.debug.print("[MENU] quit to {s}\n", .{if (to_launcher) "the launcher" else "the desktop"});
+    std.process.exit(0); // as closing the window does
```

## Details
- `src/settings_menu.zig`, document `src/ui/settings.rml`. F10 or Back+Start on any pad toggles it. A panel down the left over the held, dimmed game frame (a gradient, so the game stays in view on the right), sized for a pad and a 1280x800 handheld: dp = window height / 600 is 1.33 px there, rows are 52 dp. Three views:
  - Main: Resume, Settings, then at the bottom Quit to launcher and Quit to desktop (`.item`, `nav: vertical`).
  - Settings: the panel widens to 860 dp; tabs Display, Graphics, Controls, Other (`logic.Known.tab`, `logic.tabOf`; keys the table lacks go under Other), one tab's rows at a time. The tabs are not focusable: LB/RB, Q/E or a tap switch them, so up/down stay on the rows. Each row's help (its `;` lines in settings.ini) is hidden; a focus listener in `ui.cpp` (`FocusHelp`, capture phase on the document) copies the focused row's into `#desc`.
  - Confirm: "Quit to the desktop?" / launcher, with "No, keep playing" focused.
  B / Esc go back one view (from Main: resume). Each view change focuses a row by id (`ui_focus`, with the focus ring); Settings focuses its first control (`ui_focus_first`; hidden views and the tabs are skipped). The hints along the bottom are the pad's (A, B, LB RB) while a host pad is connected (`input.connected`), else the keys.

## Open
- Nothing recorded here.
