# Core game notes

How the game's own code runs on the host: boot, the Xbox stand-ins (disc I/O, input, camera, audio, saves, movie, pushbuffers, fog) and the guest addresses behind them. The renderer is in `../renderer/`.

- [boot-fixes.md](boot-fixes.md): index of the seven boot-order fixes (M2).
- [xapi-dvd-media-check.md](xapi-dvd-media-check.md): `sub_000E571D` DVD media check returns success.
- [async-io-default.md](async-io-default.md): `RECOMP_ASYNC_IO` on; overlapped stream reads return pending.
- [d3d-blockontime-fence.md](d3d-blockontime-fence.md): D3D BlockOnTime fence semaphore points at the device fence counter.
- [vblank-default.md](vblank-default.md): `RECOMP_VBLANK` on; vblank ticks from the toolkit.
- [xmv-frame-step-stub.md](xmv-frame-step-stub.md): the XMV step stub that said "movie ended" until M4.
- [xapi-input-hle.md](xapi-input-hle.md): XAPI input calls that feed `usb_gamepad_report`.
- [ac97-ready-default.md](ac97-ready-default.md): `RECOMP_AC97_READY` brings up the emulated APU for the sound worker.
- [sanitize-c-off.md](sanitize-c-off.md): `sanitize_c = .off` in `build.zig`, why.
- [relift-after-manual-header.md](relift-after-manual-header.md): how to re-lift after editing `seeds/manual.h`.
- [log-and-watchdog.md](log-and-watchdog.md): `otogi.log` and the `RECOMP_WATCHDOG_SECS` dump.
- [dirty-disc-reads.md](dirty-disc-reads.md): the disc-error message on streamed reads (issue #14) and its fix.
- [boot-exit-check.md](boot-exit-check.md): scripted pad run that reaches stage m000.
- [boot-unhandled-probes.md](boot-unhandled-probes.md): missing disc files and `cli`/`sti` the host does not handle.
- [frame-rate-30hz.md](frame-rate-30hz.md): Swap paced to 30 Hz on a vblank grid.
- [logic-60fps-patch.md](logic-60fps-patch.md): `logic_fps`: game logic at 60 or 72, what the xemu patch does and what needs correcting (discussion #44).
- [pad-input.md](pad-input.md): dead zones, button map, modern-pad adapter, multi-pad merge, camera inversion.
- [control-rebinding.md](control-rebinding.md): `key_*`, `pad_*` and `mouse_*` bindings, the swap, the capture, the reset (Discussion #40).
- [camera-speed-and-mouse.md](camera-speed-and-mouse.md): `cam_speed` and the mouse camera (Discussion #40).
- [field-of-view.md](field-of-view.md): the `fov` setting and how the projection uses it.
- [player-enemies-camera.md](player-enemies-camera.md): where the player, enemies and camera are in memory; freeze the world, fly the camera.
- [sdl3-host-layer.md](sdl3-host-layer.md): SDL3 as window, input and fullscreen; keyboard capture.
- [audio-xaudio2.md](audio-xaudio2.md): emulated APU and XAudio2 audio path.
- [dispatch-gate-default.md](dispatch-gate-default.md): `RECOMP_DISPATCH_GATE` on; DirectSound's IRQL lock holds, so voice writes stop landing on the wrong voice (issues #59, #41).
- [saves-path.md](saves-path.md): where saves are written and what was tested.
- [xmv-movie.md](xmv-movie.md): the attract-mode XMV trailer through the host (`DrawVerticesUP`, YUY2).
- [offscreen-render-targets.md](offscreen-render-targets.md): GL texture + FBO render targets keyed by guest Data.
- [map-pushbuffer-replay.md](map-pushbuffer-replay.md): map meshes recorded at load and replayed each frame.
- [fog.md](fog.md): `FOGTABLEMODE` NONE, unwritten `oFog` and NaN factors.
