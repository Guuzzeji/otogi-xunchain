# Boot exit check: scripted pad input reaches stage m000

Area: core-game · Status: reference · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
A scripted pad run that presses Start and A reaches stage m000 with no crash. Use it as the boot regression check.

## Where
- Settings / env: `RECOMP_PAD_SCRIPT` (time:button list).
- Files loaded: `map\m000\map.dat`, `chr\c000.dat`.

## Details
- Exit check passes: `RECOMP_PAD_SCRIPT=2000:start,4000:start,7000:a,9000:a,...` reaches stage m000
  (`map\m000\map.dat`, `chr\c000.dat`); 70 s, no crash. Idle (no input) runs the title/attract loop.
