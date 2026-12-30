# RECOMP_DISPATCH_GATE on by default (stage music muted or turned to noise mid-stage)

Area: core-game · Status: fixed (muted music reproduced and gone; the noise was never reproduced) · Issues: #59, #41
Stages: m002 (seen there; not stage-specific) · Updated: 2026-12-29

## Summary
DirectSound's only lock against its own deferred work is "raise IRQL to DISPATCH_LEVEL", which on the console's one
CPU keeps everything else out. In the toolkit that raise locked nothing, so DirectSound's DPC ran on the timer thread
while the game thread was inside DirectSound, and a voice setting could land on the wrong voice. The toolkit's one-CPU
gate (`RECOMP_DISPATCH_GATE`) makes the raise a real lock. It is now on by default.

## Symptom
- Issue #59 (Steam Deck, v0.14.0, the Linux build, m002 Forbidden Mansion): mid-stage, music and effects became
  loud broadband noise and the music never came back; the game played on; the next stage was fine. The attached
  log has no underrun line and no APU error.
- Issue #41 (closed): "the music can randomly stop".
- Both are random and were not reproducible on demand.

## Where
- Guest, DirectSound (XDK 5455, linked into the game):
  - `sub_00125B90` / `sub_00125BB2`: the lock and unlock. The lock reads the IRQL at `fs:[0x24]` and, below 2, calls
    `KfRaiseIrql(2)` through the kernel thunk at `0x173F34`; nothing else. `sub_00125D8D` takes the critical section
    `0x1454CC`, only at PASSIVE_LEVEL, so it keeps game threads apart but never the DPC.
  - DPC `0x12AFD5` -> `sub_0012AF39` (loops `KeSynchronizeExecution(0x145BA0, 0x12A8DE)`) -> `sub_0012A865` (each
    voice's handler through its vtable). A second DPC, `0x12AE66`, never ran in any test.
  - Interrupt routine `0x12B1B5` -> `sub_0012B119`.
  - Every voice update is two writes through one shared register: `0xFE8202F8` (set current voice), then the value.
    20 functions do it. 19 are bracketed by the lock (`sub_0012AC70`, `sub_0012BA68`, `sub_0012C8F6`, `sub_0012D0B7`
    ... `sub_0012EBCE`); `sub_0012B6A8` (the stream voice's segment lists, `0xFE820320` / `0xFE82035C`) is not,
    because it runs in the DPC.
- Toolkit: `xboxrecomp/src/kernel/kernel_hal.c` (`s_dispatch_gate`, `irq_config`, `xbox_IrqPost`, `dpc_run_here`),
  `xboxrecomp/src/kernel/kernel_bridge.c` (`kernel_drain_dpcs`, `kernel_run_dpc`, `kernel_vblank_mode`,
  `kernel_timer_loop_ns`), `xboxrecomp/src/apu/apu_core.c` (`apu_deliver_irq`), `xboxrecomp/src/apu/apu_vp.c`
  (`fe_method`: `NV1BA0_PIO_SET_CURRENT_VOICE` sets `NV_PAPU_FECV`, the other voice methods use it).
- Host: `src/main.zig`: sets `RECOMP_DISPATCH_GATE` to 1 unless already set (the loop of toolkit defaults).
- Settings / env: `RECOMP_DISPATCH_GATE` (`dispatch_gate = 0` in settings.ini turns it off, like any `RECOMP_` key).
  Related toolkit knobs, all left at their defaults: `RECOMP_IRQ_SAFE_POINTS`, `RECOMP_DPC_ON_RAISE`,
  `RECOMP_IRQ_SAFE_MS`, `RECOMP_IRQ_SAFE_FORCE`.

## Cause
With the gate off the IRQL is only a per-thread number. Queued DPCs run on the toolkit's timer thread whatever the
game thread is doing, and the APU interrupt routine runs on the APU frame thread after a hold-off of at most 50
frames. Measured with temporary counters in the toolkit (not committed), Windows 11, Core i5-12600K, Radeon RX 6700 XT, v0.15.0:

| 330 s run, gate off | stage 1 | m002 |
|---|---|---|
| DirectSound lock taken (raises from `0x125BAE`) | 548,398 | 485,765 |
| DirectSound DPC runs (`0x12AFD5`) | 1,046 | 1,294 |
| lock taken by a game thread while the DPC was running on the timer thread | 21 | 24 |
| DPC started while a game thread held the lock | 0 | 1 |
| lock taken while the interrupt routine was running on the APU thread | 3,321 | 2,265 |
| interrupt routine started while a game thread held the lock | 35 | 27 |
| interrupt routine delivered anyway after the 50-frame hold-off | 8 | 1 |
| raises that found another thread already at DISPATCH or above | 30,346 | 31,986 |
| "set current voice" writes (game thread / timer thread in the DPC) | 499,613 | 431,428 / 1,612 |
| voice writes that landed on a voice another thread had selected | 0 | 0 |

So the overlap is real (about 4 a minute for the DPC, hundreds a minute for the interrupt routine), and both the
game thread and the DPC on the timer thread write the shared current-voice register. A write actually landing on
the wrong voice needs the other thread's select to fall between one thread's select and its value write, a window
well under a microsecond: none in 1,360 s of counting with the gate off (these two runs, the attract movie, and the
stage tours of Tested: 8.2 million voice writes). The tours show the same overlaps in other stages: m004, m007 and
m027 in 360 s, 18 locks taken while the DPC ran, 28 interrupt routines started inside a held lock, 3,211 locks taken
while the interrupt routine ran.

Widening that window shows what such a write does. With a temporary 300 us busy-wait after the DPC's "set current
voice" and 20 us after the game thread's, gate off, m002: 335 misdirected voice writes in 230 s, and the stage music
went silent from the start of the stage. The APU trace (`RECOMP_APU_TRACE`) shows why: the music stream voice
(`v=238`, `fmt=5981E0C3`) kept fetching samples but its volume read `vol=FFF/FFF` (full attenuation) instead of
`300/300`. A volume the game meant for another voice had landed on it. That is "the music stops" with the stream
still being read and nothing in the log (#41). The same mechanism with a format or pitch write (8 of the locked
functions write `0xFE820304`, the voice format) would make the music voice play its data as noise until the stage
rebuilds its voices, which is what #59 describes; that case was not produced.

Music also went missing with no widening. On Linux (WSL2, the same script: boot, warp to m002, 200 s) the stage's
music bed was absent from the recorded audio in 3 of 8 gate-off runs and in 0 of 8 gate-on runs, while Windows game
runs loaded the same PC (numbers in Tested). Those runs had no per-voice trace: that the three are the misdirected
write seen above is read from the audio level and from the gate removing them, not from the voice's registers.

## Fix
The gate makes the transition to DISPATCH_LEVEL take one process-wide lock: thread raises, DPCs and
`KeSynchronizeExecution` are serialized, interrupt routines are delivered holding it or posted to its holder and run
at the holder's next kernel call or release, and queued DPCs are drained by the guest thread at its raise and
release. It was written for this class of race in two other titles and left opt-in.

Commit `d57bd71` (Fix stage music cutting out mid-stage; turn the DISPATCH gate on):
```zig
    //  RECOMP_DISPATCH_GATE: a raise to DISPATCH_LEVEL is a real lock, as on the
    //    console's one CPU. DirectSound's only lock against its own DPC is that
    //    raise; without it the DPC's voice-register writes mix with the game
    //    thread's and land on the wrong voice (music muted or noise, issue #59).
    //    It also moves vblanks to the toolkit's 60 Hz schedule.
    inline for (.{ "RECOMP_KEYBOARD", "RECOMP_ASYNC_IO", "RECOMP_VBLANK", "RECOMP_AC97_READY", "RECOMP_HEAP_RECLAIM", "RECOMP_DISPATCH_GATE" }) |v| {
        if (std.c.getenv(v) == null) host.setEnv(v, "1");
    }
```

What else the gate changes: with it on, `RECOMP_VBLANK=1` means the toolkit's 60 Hz vblank schedule
(`kernel_vblank_mode`: paced, PCRTC/PMC enables honoured, an ack thread) instead of the 10 ms tick, so the log line
reads `vblank N: last 600 in 10000 ms` where it read `(tick): last 600 in 15000 ms`; and the timer thread runs
`kernel_timer_loop_ns`. The game's pacing is the host's Swap (30 Hz), so nothing visible moved (see Tested).

## Tested
Windows 11, Core i5-12600K, Radeon RX 6700 XT, d3d11, 2x, 144 Hz, played through a Remote Desktop session;
`RECOMP_PAD_SCRIPT` boot, `logs\cheat` warps, `RECOMP_AUDIO_WAV` (what the APU hands the device), `RECOMP_AUDIO_HOST=1`
(what the device took). Linux: WSL2 (Ubuntu, PulseAudio through WSLg, GL over d3d12) on the same PC. All on
2026-12-29. The counter runs, tours, boots and movie used the build with the temporary counters; the default-build
runs, the soak, the matched boots and the last Linux run used the tree as committed.

- Counters, gate on, same script as the table: every overlap row 0 (330 s stage 1 + m002, 700,198 locks, 1,286 DPC
  runs, 9,056 interrupt routine runs). With both windows widened as above, gate on: 0 misdirected writes of
  1,489,634 (gate off: 335 of 1,490,688), music voice at `vol=300/300` where gate off read `vol=FFF/FFF` in 124 of
  its 217 one-second samples, music present through the stage.
- The default: with `RECOMP_DISPATCH_GATE` not set the log prints `[IRQ] one-CPU DISPATCH gate on` and
  `vblank N: last 600 in 10000 ms` (Windows and Linux); with `RECOMP_DISPATCH_GATE=0` neither, and the vblank line
  is back to `(tick): last 600 in 15000 ms`.
- Soak, m002, default build: 1,227 s (20.5 min), 18 min of it in the stage with a button pressed every second.
  - Audio, per 10 s of the WAV: RMS 3,705-6,931 in the stage, no second under 1,000 after second 85;
    zero-crossing rate 0.013-0.054 per 10 s, 0.162 in its highest second (white noise is about 0.5); 0 seconds
    with RMS over 300 and a rate over 0.35. The level rises by half at 240 s and peaks reach full scale in 300
    of the 987 seconds after that; the gate-off run of the same script does the same (rise at 240 s, full-scale
    peaks in 25 of its last 88 s), so that is the stage. The music file was still being read when the run ended.
  - Pacing: 172 of 172 `[GL]` samples in the stage at 30 fps, guest 2.5-4.3 ms a frame (gate off, 330 s: 2.3-4.8).
    600 vblanks in 9,984-10,001 ms in all 122 windows, 35 late acks in 19 of them (longest 9 ms), `ack give-ups 0`.
  - `[IRQ]`: 16 vblank and 244 APU interrupts posted to the gate's holder; 16 and 225 run on the holder, 19 on the
    poster's retry; `forced 0`, `ungated 0`, longest wait 0.54 ms, `wait logs 0`, `refused 15` (a safe point that
    could not run the routine there; it ran at the next).
- Linux, boot then warp to m002, 200 s, alternating gate off and on. Median one-second RMS of the WAV over
  135-195 s (music and effects about 4,400; effects alone under 1,000):

  | pair | gate off | gate on |
  |---|---|---|
  | 1 | 472, 50 of 60 s under 1,000: no music | 4,066 |
  | 2 | 803, 45 of 60 s under 1,000: no music | 4,472 |
  | 3 | 4,470 | 4,330 |
  | 4 | 4,413 (WAV ends at 150 s: WSLg's audio device stopped taking samples) | 4,458 (no audio device could be opened; the WAV is the tap alone, 166 s) |
  | 5 | 4,385 | 4,415 |
  | 6 | 4,378 | 4,389 |
  | 7 | 4,456 | 4,429 |
  | 8 | 432, 41 of 60 s under 1,000: no music (gone from 102 s) | 4,410 |

  Music missing in 3 of 8 with the gate off, 0 of 8 with it on; `[CHEAT] status` says m002 in all 16, and no run
  has a noise-like second. A ninth gate-on run, of the tree as committed with the variable not set: 4,278, music
  present. Windows runs of the game loaded the PC during pairs 1-8.
- Stage tours by warp, gate on (three runs): m001, m002, m004, m007, m027 reached, `[CHEAT] status` in each, 30 fps
  outside the loads, 0 overlaps of 600,352 locks in the m004 + m007 + m027 run. Level per 10 s: m001 2,200-3,200,
  m002 3,400-4,900, m004 4,300-6,200, m027 2,300-5,600. m007 is 700-1,400 with the gate on and 400-1,600 with it
  off: that stage is quiet either way. The gate-off tour (m004, m007, m027) reached the same stages; its audio
  device stopped taking samples at 70 s (`[APU] audio device stopped consuming`), so there is no gate-off audio
  for m004 and m027.
- Boot to stage 1: 5 of 5 with the gate on (`[CHEAT] status: stage m001`, 30.0 fps).
- Attract movie: title left idle, gate on and off. The trailer starts at the same second (50 s), the shots at frames
  1800, 2400, 3000 and 3600 are byte-identical between the two, the audio's per-second level matches. No stall.
- `[IRQ]` lines in the other gate-on runs: on Windows at most 11 vblank and 27 APU interrupts posted per 10 s, longest
  wait 2.5 ms, late acks (D3D's vblank DPC acking more than 2 ms after the interrupt) in most runs, up to 108 a run
  and 32 ms, `ack give-ups 0`. On Linux the longest wait for an APU interrupt was 2-198 ms (over 50 ms in 3 of the
  8 runs of the pairs; 2.4 ms in the ninth run, with no other game running) and 4 of 9
  runs have one `ack give-ups 1` in their first 10 s; the music was present in all of them. `forced 0`, `ungated 0`,
  `wait logs 0` everywhere. No `[IRQLBUG]`, `[IRQLHOLD]`, `[IRQ] wait`, watchdog or `[CRASH]` line in any run.
- Host audio underruns (`[XA2] underrun`, `[AUDIO-HOST] starve`: the device ran dry, about 11-15 ms of silence each):
  seen with the gate on and off. Eight matched boots of 95 s, alternating: gate off 1, 1, 0, 3 underruns (2 starves,
  22 ms); gate on 4, 2, 0, 1 (4 starves, 45 ms). The soak had 1 underrun and 1 starve (14 ms) in 20 min. The seconds
  with a gap over 15 ms between two audio submits vary from 0 to 58 % from run to run whatever the gate (the
  session was a Remote Desktop one).
- `zig build test` (13 of 13 steps) and `zig build setup` pass.

## Details
- `RECOMP_DISPATCH_GATE=0` (or `dispatch_gate = 0` in settings.ini) puts the old scheduling back, for a bisect:
  `loadSettings` turns any `key = value` into `RECOMP_<KEY>` before the defaults are set, and the launcher's
  settings editor leaves lines it does not know alone.
- The toolkit's comment above `s_gate_on` says one other title stalled at its first movie in one run in a few with
  the gate. Otogi's only movie is the attract trailer (`otogi_us_promo.xmv`, [xmv-movie.md](xmv-movie.md)).
- How the counters were taken (to repeat them): in `irql_track_gated` count raises whose guest caller
  (`g_xbox_kernel_caller`) is `0x125BAE` and whether a DPC or interrupt routine is in flight on another thread; in
  `kernel_run_dpc` and `apu_call_isr` mark the routine in flight; in `mcpx_apu_vp_write` keep each thread's last
  "set current voice" (`0x2F8`) and count writes to `0x2FC`-`0x3DC` whose `NV_PAPU_FECV` is not that value.
- Per-voice state while playing: `RECOMP_APU_TRACE=1` prints `[APU-VSTAT]` once a second (format, volume, RMS,
  zero-crossing rate); it also prints every register write, which slows the game thread.
- A missing music bed shows in a `RECOMP_AUDIO_WAV` capture as the one-second RMS falling from about 4,400 to under
  1,000 in m002 while `[READ]` lines for the stream go on.

## Open
- Test runs stepped by a script keep the gate off, as their threads take turns; those on the PC's clock have it on
  (`../toolchain/test-harness.md`, 2026-12-30).
- The loud noise of #59 was never reproduced, with or without the gate. What is shown: the race exists, it puts
  voice writes on the wrong voice, that mutes the music, and the gate closes it. That the noise is the same race
  with a different write is the likely reading, not a measurement.
- The fault is rare and random, so no run proves it gone: the evidence is the counters (0 overlaps in every gate-on
  run) and 0 of 9 Linux runs without music against 3 of 8. Eight runs a side is a small sample (3 of 8 against
  0 of 8 is p = 0.1, one-sided).
- Not run on a Steam Deck or in the SteamOS VM; Linux was WSL2 only. The soak was m002 only.
- Whether the gate makes host audio underruns more frequent is not settled: 7 against 5 in the matched boots is
  inside the run-to-run spread, and the earlier unmatched runs (6 of 12 gate-on runs with an underrun, 0 of 5
  gate-off) were taken under different loads.
- If a stall ever shows up with the gate, the log names it: `[IRQ] wait: ... gate holder tid N has reached no safe
  point`. A narrower fix would be to serialize only the APU front-end select-and-write sequence in the toolkit.
