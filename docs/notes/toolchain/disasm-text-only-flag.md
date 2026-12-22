# disasm --text-only drops functions the game calls

Area: toolchain · Status: known gap · Issues: none
Stages: none (milestone M1, M2) · Updated: 2026-12-21

## Summary
Do not use `--text-only` with disasm: the game calls code in its other sections too. The full run finds about 360 more functions in `.text` alone.

## Where
- Toolkit: `xboxrecomp/tools/disasm`: the `--text-only` option.
- Lift: see `lift-pipeline.md` for the full command.

## Details
- Do not pass `--text-only` to disasm: Otogi's D3D/D3DX/XGRPH/DSOUND/XMV/XPP sections are code the game calls.
  Full run: 6231 functions (.text 4709, DSOUND 506, D3DX 430, D3D 289, XPP 198, XMV 71, XGRPH 28).
  `--text-only` reports 5067 in .text; the full run drops ~360 of those. Worth checking if M2 hits missing functions.

## Open
- Check this if M2 hits missing functions.
