# 78 untranslated instructions from the lift, and which ones matter

Area: toolchain · Status: known gap · Issues: none
Stages: none (milestone M1, M2) · Updated: 2026-12-21

## Summary
The lifter leaves 78 instructions untranslated (20 mnemonics) as `recomp_unimpl()` calls. Most sit in data or unreachable bytes; `sub_000E88E4` (`sgdt` and a far jump) needs an override in M2.

## Where
- Lifted C: `src/recomp/gen/` (gitignored); the `recomp_unimpl()` calls are emitted there.
- Functions named below are the lifter's `sub_` names from the M1 run; they are not in git.

## Cause
Each untranslated instruction is classified by its containing function (M1 run). Commit: not found (the identifiers appear in the M1 notes, commit `482030d`; the lifted C is gitignored).

## Details
- 78 untranslated instructions (20 mnemonics). The lifter emits `recomp_unimpl()` for each, so any that run are logged.
  Classified by containing function:
  - Data lifted as code, never called: `sub_00155118` (100 KB in XMV) and `sub_00154FE0` (daa/aaa/das/aas/clts/lldt/lsl).
  - Jump-table bytes after a final `jmp`, so unreachable: `sub_000CF460`, `sub_000EB0D0`, `sub_0011620A`, `sub_0011D415`.
  - Real, harmless as no-ops: `cli`/`sti` in `sub_000E5E7D`, `wbinvd` in `sub_000FFAB0` (D3D).
  - Real, needs an override in M2: `sub_000E88E4` does `sgdt` and a far jump (writes a GDT entry).

## Open
- `sub_000E88E4` needs an override in M2.
