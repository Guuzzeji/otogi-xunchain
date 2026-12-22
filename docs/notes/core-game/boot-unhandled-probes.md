# Files and instructions the boot probes but does not handle

Area: core-game · Status: open · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
Files the game probes for that are missing on the disc too, and two `cli`/`sti` instructions the host does not handle. Both are harmless so far.

## Where
- Guest: `0x00171BA5` (`cli`), `0x00171BB6` (`sti`), XPP USB code.
- Assets: `sfx\s000_00.dds` and the like, `media\distortion.dds`.

## Details
- Missing on disc too (the game probes them): `sfx\s000_00.dds` etc., `media\distortion.dds`.
- Unhandled but harmless so far: `cli`/`sti` at `0x00171BA5`/`0x00171BB6` (XPP USB code).

## Open
- Nothing breaks yet. Revisit if a stage fails on one of these files or if USB pads are added.
