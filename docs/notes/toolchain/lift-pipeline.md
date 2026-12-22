# Lift pipeline: the commands that turn default.xbe into src/recomp/gen

Area: toolchain · Status: reference · Issues: none
Stages: none (milestone M1) · Updated: 2026-12-21

## Summary
The lift runs five toolkit steps from `xboxrecomp/`, then `recomp` writes the C that `zig build` links. Its last run translated every function.

## Where
- Toolkit: `xboxrecomp/tools/xbe_parser`, `xboxrecomp/tools/disasm`, `xboxrecomp/tools/func_id`, `xboxrecomp/tools/abi_analysis`, `xboxrecomp/tools/recomp`.
- Output: `src/recomp/gen/` (gitignored, lifted C).

## Details
- Pipeline, run from `xboxrecomp/` with `../.venv/Scripts/python -m tools.<step>`:
  `xbe_parser ../game/default.xbe --json ../game/otogi_analysis.json`, `disasm ../game/default.xbe -v`,
  `func_id`, `abi_analysis`, `recomp ../game/default.xbe --all --split 250 --gen-dir ../src/recomp/gen`.
- recomp: 6232/6232 translated, 0 failed, ~720k lines in 25 files (29 MB). Builds under `zig cc` in ~30 s.
