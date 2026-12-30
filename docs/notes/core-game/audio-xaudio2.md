# Audio: emulated APU and XAudio2 (title music and movie sound)

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M2, M4) · Updated: 2026-12-21

## Summary
Audio goes through the emulated APU and XAudio2. Title music and movie sound play. The emulated APU needs `RECOMP_AC97_READY` (see boot notes).

## Where
- Host: `src/main.zig` (`RECOMP_AC97_READY` brings up `mcpx_apu_init_standalone`); XAudio2 via the toolkit.
- Settings / env: `RECOMP_AC97_READY`.
- Commit: `54c7c1f` (M2 (part): boot to the title/attract loop) added the flag; see [ac97-ready-default.md](ac97-ready-default.md).

## Details
- Audio: already worked through the emulated APU and XAudio2 (`RECOMP_AC97_READY`); title music and movie sound play.
- Stage music muted or turned to noise mid-stage (issues #59, #41): DirectSound's DPC ran beside the game thread; see [dispatch-gate-default.md](dispatch-gate-default.md).
