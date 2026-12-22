# Pushbuffer replay gaps

Area: game-runtime · Status: known gap · Issues: none
Stages: none seen · Updated: 2026-12-21

## Summary
Two things the recorded-pushbuffer replay does not handle yet. Neither has been seen in a stage.

## Symptom
None seen.

## Where
- Host: `src/gl_hle.zig` `recordDraw` / `replay`: recorded pushbuffers only exist for pushbuffers recorded on the host.
- Host: `src/gl_hle.zig` `genFs`: the texture modes that still sample as 2D.

## Cause
Not applicable (known gap).

## Fix
Not applicable.

## Tested
Not applicable.

## Details
- Gaps: a pushbuffer not recorded on the host (loaded from disc) draws nothing (none seen); BUMPENVMAP_LUM and the dot-product texture modes still sample as 2D (none seen).

## Open
- BUMPENVMAP_LUM and the dot-product texture modes (see `bumpenvmap-texture-mode-6.md`).
