# Steam Deck playtest, 2026-12-22: audio noise, 4:3 culling, edge column, quit relaunch, pad scroll, pause audio

Area: game-runtime · Status: open (2 and 3 fixed 2026-12-29; the rest: causes found by reading code) · Issues: #59, #60, related #41, #9
Stages: m002 (audio noise), m001 (culling) · Updated: 2026-12-29

## Summary
A player's list from a Steam Deck OLED (SteamOS game mode, v0.14.0 and v0.15.0). Six problems, each traced to code.
Two have issues (#59 audio noise, #60 enemies popping); four have none. Fixed so far: 2 (culling, here) and 3 (edge column, in its own change).

## 1. Audio turns to noise until the next stage (#59; #41's "music can randomly stop" is likely the same family)

### Symptom
Mid-stage (m002, Forbidden Mansion) the music and effects became loud broadband noise and the music never came
back; the game played on. The next stage was fine. A 5 s phone video shows the game's own PAUSE screen with the
noise still playing. Its audio has no repeat period (autocorrelation peaks under 0.2), so it is not a stuck
buffer: a voice is playing memory that is not its audio.

### Where
- Guest: `sub_00125B90` / `sub_00125BB2`: DirectSound's lock and unlock, 69 call sites. The lock is only
  `KfRaiseIrql(DISPATCH_LEVEL)`; `sub_00125D8D` takes the critical section `0x1454CC` only at PASSIVE_LEVEL.
- Guest: `sub_0012B1B5` -> `sub_0012B119`: the APU interrupt routine; queues the DPC at `this+0x4C8`.
- Guest: `0x12AFD5` -> `sub_0012AF39` -> `sub_0012A865`: the DPC; calls each voice's handler (vtable `+0x14`).
- Guest: `sub_0012B6A8`, `sub_0012BA68`: program a stream voice's segment lists as two writes,
  `0xFE8202F8` (set current voice) then `0xFE820320` / `0xFE82035C` (list A / B). 21 sites write `0xFE8202F8`.
- Toolkit: `xboxrecomp/src/kernel/kernel_hal.c` (`g_current_irql` is thread-local; the one-CPU gate
  `s_dispatch_gate` is opt-in, `RECOMP_DISPATCH_GATE`), `kernel_bridge.c` `kernel_drain_dpcs` (DPCs run on the
  timer thread), `xboxrecomp/src/apu/apu_core.c` `apu_deliver_irq` (the routine runs on the APU frame thread after
  at most 50 held-off frames), `apu_vp.c` `fe_method` (`NV_PAPU_FECV`, `ssl_base_page` are one shared "current").
- Host: `src/main.zig` never sets `RECOMP_DISPATCH_GATE`, so the gate is off.

### Cause (not reproduced)
On the console one CPU runs everything, so raising IRQL to DISPATCH_LEVEL is DirectSound's whole lock against its
own DPC. Here the level is a per-thread number and the gate that would make it a lock is off. The DPC (timer
thread) and the interrupt routine (APU frame thread) run beside the game thread and the sound-stream worker while
they are inside DirectSound. Every voice write is "set current voice, then write": interleaved, a write lands on
another voice (a format, a buffer base, a segment list), or DirectSound's packet lists are edited from two
threads. A stream voice then plays memory that is not its audio until the stage's voices are rebuilt. The
toolkit's own comments record this race freezing two other titles (`kernel_hal.c`, above `s_gate_on`).

What the log of #59 shows: the music file (`map_bgm.dat`, handle `4800000A`) was read in order to the end of the
stage, every read complete, and no `[SDL3] underrun` or `[APU]` error. The disc side and the output device are
not the cause.

### Open
- Reproduce: run with `RECOMP_APU_TRACE=1` (per-voice zero-crossing rate, `apu_vp.c` `vp_stat_samples`; noise is
  about 0.5) and compare `RECOMP_DISPATCH_GATE=1` with the default over long sessions.
- The gate changes when DPCs and interrupts run; the toolkit notes one title stalling at a movie with it. It needs
  a full playtest (title, movie, stage loads) on Windows and Linux before it becomes the default.
- `apu_vp.c` `voice_get_samples` never clears a finished list's `count`, as in xemu: a stream whose next list was
  not programmed replays the old segment table. Not shown to matter here.

## 2. Objects cull at the 4:3 frustum in widescreen (#60)

### Symptom
Enemies and objects near the left and right edges pop in and out with camera movement. Worse with `fov` above 1.

### Where
- Guest: `sub_00016A80(fov, ratio, near, far, &campos)`: builds the cull planes from `tan(fov * 0.5)`
  (`0x174494` = 0.5) into `0x1E79B8`, `0x1E79C8`, `0x2089D8`, `0x1E6998`, `0x1E69B0`, `0x1E6994`. One caller:
  `sub_000428A0` (the stage camera), return address `0x42984`, with fov `[0x1E6818]` and ratio h/w.
- Guest: `sub_000167B0`: the sphere test (24 call sites); transforms by the view matrix `0x1E6910`, tests those planes.
- Host: `src/manual.zig` `sub_000E983E`: widens only the projection matrix's arguments.

### Cause
The cull frustum is not derived from the projection matrix. `sub_000428A0` passes the game's own fov and 4:3
ratio to `sub_00016A80`, which never sees the widened aspect or the `fov` setting. Spheres wholly inside the
outer part of the wide view are culled. `../core-game/field-of-view.md` said the opposite and is corrected.

### Fix
`sub_00016A80` is wrapped (`seeds/manual.h`, so a relift): a 3:4 ratio is divided by `gl_hle.wide()` and fov gets
the `fov` setting with `sub_000E983E`'s cap. Arguments at entry: `[esp+4]` fov, `[esp+8]` height / width,
`[esp+12]` near, `[esp+16]` far, `[esp+20]` the eye position.

Commit `58d95c9` (Fix objects culled at the sides in widescreen and with a wider field of view):
```zig
extern fn sub_00016A80_gen() void;
export fn sub_00016A80() void {
    const ratio: *volatile f32 = @ptrCast(mem32(g_esp + 8));
    if (@abs(ratio.* - 3.0 / 4.0) < 0.01) {
        ratio.* /= @import("gl_hle.zig").wide();
        const fov: *volatile f32 = @ptrCast(mem32(g_esp + 4));
        fov.* = @min(fov.* * @import("cheats.zig").envScale("RECOMP_FOV"), 2.6);
    }
    sub_00016A80_gen();
}
```

### Tested
Windows, d3d11, scale 2, 2560x1440 window, m001's opening view, the same pad script with the wrap on and off
(`logs\cheat` `cull`, visible of tested per call site of `sub_000167B0`): `0x264D6` 6 of 6 (was 4), `0x27F8E` 29 of
246 (was 12), `0x3685E` 30 of 114 (was 24), `0x45AC1` 1 of 1 (was 0). Not tested: Linux, `fov` above 1, a Deck.

### Open
Other cull paths (map sectors) were not checked.

## 3. One column missing at the right edge

### Symptom
A thin strip at the right edge of the stage-select screen where the tiled background does not reach (photo).

### Where
- Host: `src/gl_hle.zig` `extend2d` (`off = (bbw() - 640) / 2`), `bbSpan`, `bbw`.

### Cause
`bbw()` is 853, so the pillars total 213 px, an odd number. `off` is 106 and both edges move by 106: the right
edge lands on 746 of 853 and the last guest column (2 host columns at `scale` 2) keeps the clear colour. The 4:3
middle is likewise 106 px left, 107 px right. Not the 16:10 screen: the image is 1280x720 there with 40 px bars
top and bottom, since `wide()` only knows 16:9.

### Fix
In its own change (branch `fix/right-edge-column`), with a second cause found while testing it (`blitWindow` one
column narrow on 16:9 windows): the code and the test are in `../renderer/widescreen.md`.

## 4. Quitting fast sometimes starts the game again

### Where
- Launcher: `setup/window_sdl.cpp` `pad` (`held`, the `SDL_WINDOW_INPUT_FOCUS` test), `setup/main.zig` `play`.
- Game: `src/settings_menu.zig` `quit`.

### Cause (not reproduced)
The launcher stays open behind the game with Play focused, and pumps events every 100 ms while unfocused. The A
press that confirms the quit closes the game at once; if the launcher has not yet read that press, its next pump
handles the focus change first and then takes the press as a new one, which clicks Play. A second quick tap
after the game closes does the same. When the launcher started the game, "Quit to launcher" and "Quit to
desktop" end the same way: the second launcher sees the lock and exits.

### Open
Fix not written: after focus returns, ignore the pad until every button has been seen released (both `pad()`s;
`setup/window.cpp` has the same shape).

## 5. A pad cannot scroll a log or a page with nothing focusable below

### Where
- Launcher: `setup/window_sdl.cpp` and `setup/window.cpp` `pad` (left stick and d-pad only, sent as arrow keys),
  `setup/ui/theme.rcss` `.logview, #log` (`overflow: auto`, no `tab-index`), `setup/ui/launcher.rml` (the
  Install and Help logs). Game: `src/ui.cpp` `ui_pad` has the same gap, with nothing to scroll yet.

### Cause
Scrolling only happens when focus moves to an element out of view. The logs hold nothing focusable. What's new
already works because its cards are focusable (`.card.release { tab-index: auto }`).

### Open
Fix not written: right stick scrolls the focused element's closest scrollable container; make the logs focusable.

## 6. The pause menu does not stop the sound

### Where
- Host: `src/debug_menu.zig` `holdFrame`, `src/gl_hle.zig` (the render thread's hold loop).
- Toolkit: `xboxrecomp/src/apu/apu_core.c` `mcpx_apu_frame_thread` (`pause_requested`).

### Cause
F10 / Back+Start holds the game thread in its swap. Nothing tells the APU: its frame thread keeps mixing every
voice. The music runs until its queued stream packets are used up (a few seconds); looping effects (fire) never stop.

### Open
Fix not written: pause the APU frame thread while the menu is open (the toolkit's `pause_requested`, which has
no public call yet).

## Not found
The player also saw 2D "clipped to 4:3 for a second or two, then unclipped". The wide-or-4:3 choice is made per
draw (`gl_hle.zig` `wideNow`, 2 swaps; `isMovie`, 30 frames; the 60-frame window after a full-width copy), so a
timed window is the likely kind of cause, but none was pinned down. A `logs\drawlog` of an affected frame would show it.
