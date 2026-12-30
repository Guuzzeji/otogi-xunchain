# Pause menu (F10 / Back+Start): Main, Settings and Confirm views

Area: ui · Status: reference · Issues: #10 (was the settings page) · Stages: m000, m001 · Updated: 2026-12-29

## Summary
F10 or Back+Start opens a controller-friendly pause panel over the held game frame with Resume, Settings, Quit to launcher and Quit to desktop. Settings are split into tabs; the rows and their values are in `pause-menu-settings-rows.md`, the quit paths in `quit-to-launcher.md`.

## Where
- Host: `src/settings_menu.zig` (views, focus, `quit`, `ui_focus`, `ui_focus_first`).
- Document: `src/ui/settings.rml`.
- Host: `src/ui.cpp` `FocusHelp` (copies the focused row's help into `#desc`).
- Shared logic: `setup/logic.zig` (`Known.tab`, `tabOf`).
- The hold: `src/debug_menu.zig` `holdFrame`, looped on by `src/gl_hle.zig` `renderThread`; the sound chip's side is `xboxrecomp/src/apu/apu_core.c` `mcpx_apu_host_pause`.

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

## 2026-12-29: the sound played on while the menu was open

### Symptom
A Steam Deck player: "the pause menu doesn't stop the audio track immediately (a few second delay? actually not all audio is stopped, e.g. fire sound effect loops)". Measured on Windows at the start of m001 with the v0.15.0 build (`ea735f0`): after F10 the music played for another 1.1 s, then the output was digital silence until the menu closed, while the chip kept handing the device 48,000 samples a second.

### Cause
The menu holds only the game thread: `renderThread` loops on `debug_menu.holdFrame()` and never takes the next frame, so the game blocks in Swap. Nothing told the emulated sound chip. Its frame thread (`mcpx_apu_frame_thread`) went on mixing every active voice: a streamed voice until the packets queued for it ran out (the game's stream reads stop with the game), a looping buffer voice for good.

### Fix
`renderThread` tells the APU when the hold starts and ends. `mcpx_apu_host_pause` sets `host_paused`, a flag of its own beside `pause_requested`, and the frame thread idles on it between two 32-sample frames: nothing is mixed, no voice or stream position moves, no interrupt is raised. It reuses the existing idle branch, so the drain is not counted as an underrun (`xa2_expect_drain`) and the host accounting starts a new baseline (`hs_rebase`). Why a separate flag: the title's other threads keep running during the hold and an FECTL/SECTL write from them clears `pause_requested` ("started by the title"); and the resume must not start a chip the title has switched off. The call only takes the APU lock to set the flag and signal; it does not wait for the frame thread.

Commit `3a3540f` (Stop the sound while the pause menu holds the game):
```zig
// src/gl_hle.zig, renderThread
+        var held = false;
         while (debug_menu.holdFrame()) {
+            if (!held) mcpx_apu_host_pause(1);
+            held = true;
             serveSync();
             showFbo(hold[1 - hold_at].fbo);
             host.sleepMs(10);
         }
+        if (held) mcpx_apu_host_pause(0);
```
```c
/* xboxrecomp/src/apu/apu_core.c, mcpx_apu_frame_thread */
-        if (d->pause_requested && !g_test_tone.active && !g_mixer_active_count) {
+        if (d->host_paused ||
+            (d->pause_requested && !g_test_tone.active && !g_mixer_active_count)) {

+void mcpx_apu_host_pause(int paused)
+{
+    MCPXAPUState *d = g_state;
+
+    if (!d)
+        return;
+    qemu_mutex_lock(&d->lock);
+    d->host_paused = paused != 0;
+    qemu_cond_signal(&d->cond);
+    qemu_mutex_unlock(&d->lock);
+}
```

### Tested
Windows 11, Radeon RX 6700 XT, ANGLE D3D11, XAudio2 (4 x 512-sample buffers), a 1706x960 window, vsync on, `framerate = 0`. Booted to m001 by `RECOMP_PAD_SCRIPT`, keys and clicks by `PostMessage` ([testing-menus-by-script.md](testing-menus-by-script.md)), `RECOMP_AUDIO_HOST=1` and `RECOMP_AUDIO_WAV`, every output line stamped with the time it was read. "Extra" below is what was submitted across a pause beyond the time the menu was closed, so it holds the delay from the key press to the hold (up to a game frame or two) and the delay to the stop.

| Run | Menu open | Samples submitted while open | WAV |
|---|---|---|---|
| `ea735f0`, F10 at 80 s, again at 100 s | 20.0 s | all of them, 48,000 a second | 111.0 s of a 112 s run: 1.1 s of music after the key, then silence |
| fix, same keys (two runs) | 20.0 s | 832 extra (17 ms); 5,088 extra (106 ms) in a run made while a second copy of the game ran in WSL | 90.97 s both |
| fix, F10 eight times 0.4 s apart | 4 x 0.4 s | 7,760 extra (40 ms each time) | |
| fix, then F10 at 85 s, again at 145 s | 60.0 s | 1,968 extra (41 ms) | 97.60 s of a 160 s run |
| fix, F1 menu Pause at 79 s, Step frame five times, Pause off at 95 s | 16.0 s | 5,648 extra (118 ms, the five stepped frames in it) | |

- After every resume the report lines came once a second again at 47,900 to 48,100 samples a second; no underrun, starve or refused submit at or after any pause or resume, and no "[APU] audio device stopped consuming" line. (One run had one underrun, 40 ms, 23 s before its first pause: a 75 ms gap between two submits while the game was playing.) `[NV2A] vblank` stayed at 600 per 15 s through the 60 s pause.
- The music went on where it stopped: the stream's last read before the 60 s pause was at file offset 29063168 and the first after it at 29136896, the next 73,728-byte packet, 0.38 s after the menu closed. (Without the fix the stream ran dry during the pause and the game refilled it with three reads at once on resume.)
- The game is quiet during the hold: about 450 kernel calls per 2 s against 35,000 while playing (700 without the fix), so no guest thread spins on the stopped chip.
- F1 menu: the Pause toggle held and released the game (screenshots), and each Step frame click ran one game frame (about 560 kernel calls each).
- Linux: built in WSL2 (Ubuntu, Mesa D3D12, SDL3 audio on PulseAudio) and run to m001 with the menu opened by a test-only timer (not committed). 20 s open: 1,424 samples extra (30 ms). Three open/close pairs 0.3 s apart: 3,840 extra (27 ms each). `underruns=0`, `starves=0`; the music went on after each.

### Open
- Not tried on a Steam Deck or in the SteamOS VM, and not with a scene that has a looping effect (the fire the player named): the stage start used here has only the music stream and voice-over. The frame thread mixes nothing at all while held, so a loop cannot play, but that scene itself was not reproduced.
- The sound stops and starts with a hard cut (the device plays out the 40 ms it has queued): no fade.
- The game's own pause (Start) is the game's business and was not touched.
- In the run made while a second copy of the game was running in WSL, the stage music faded out at the start of m001 (20 s before the first pause) and stayed silent while its stream was still being read. Not seen in the four other runs with the fix that reached the stage (three on Windows, one on Linux) or in the run without it. Not explained; the fix changes nothing before the first hold.

## Open
- Nothing recorded here.
