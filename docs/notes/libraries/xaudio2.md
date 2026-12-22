# XAudio2 (Windows audio backend of the toolkit)

Area: libraries · Status: reference · Issues: none
Stages: none (milestone M0, M4, M8) · Updated: 2026-12-21

## Summary
The toolkit's APU drives audio through XAudio2 on Windows (`apu/apu_xaudio2.c`), linked as the system DLL
`xaudio2_8`. On Linux the same interface is backed by SDL3 audio (`src/apu_sdl3.c`).

## Where
- Link: `build.zig` Windows link list includes `"xaudio2_8"` (line ~72; first added in e74a418, M0).
- Toolkit source: `xboxrecomp/src/apu/apu_xaudio2.c` and `apu_xaudio2.h`, in the common `toolkit_c` list in `build.zig`.
- Linux replacement: `src/apu_sdl3.c` (includes `apu_xaudio2.h`, "xboxrecomp's POSIX backend ... on an SDL3 audio stream").
- Buffer size knob: `RECOMP_AUDIO_BUF_SAMPLES` (in `src/apu_sdl3.c`, "as XAudio2").
- Files that use it: `build.zig`, `src/apu_sdl3.c`, `xboxrecomp/src/apu/apu_xaudio2.c`.

## Details
- Why: the original roadmap's next-steps list has "Audio: APU to XAudio2" (the toolkit's own audio path, reused as it is). `../core-game/audio-xaudio2.md`: "already worked through the emulated
  APU and XAudio2 (`RECOMP_AC97_READY`); title music and movie sound play."
- Commit `fa4dbca` says "XAudio2 still plays" after the move to SDL3 for input and window.
- `build.zig` `toolkit_windows` also lists `apu/apu_sdl2.c`, but its whole body is inside `#if !defined(_WIN32)`,
  so it compiles to nothing on Windows; `apu_xaudio2.c` is likewise inside `#if defined(_WIN32)`. Linux leaves
  `apu_sdl2.c` (SDL2) out and uses `src/apu_sdl3.c` instead.
