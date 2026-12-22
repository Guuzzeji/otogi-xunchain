# REA cannot open XBE on Windows; static analysis options

Area: toolchain · Status: reference · Issues: none
Stages: none (milestone M0, M3) · Updated: 2026-12-21

## Summary
The REA Ghidra provider rejects XBE files, so the header was decoded by hand. Static analysis at M3 needs the ghidra-mcp server with an XBE loader, or a PE wrapper of the XBE.

## Where
- External: REA (`reverse-engineer-anything` skill) and the ghidra-mcp server; no repo file.

## Details
- REA on Windows cannot open XBE: Ghidra provider accepts only PE (and raw 6502); raw-binary x86 is rejected. Header was decoded by hand instead.

## Open
- For M3 static analysis use the ghidra-mcp server with an XBE loader, or a PE wrapper of the XBE.
