# Python and Capstone (the lifter's runtime)

Area: libraries · Status: reference · Issues: none
Stages: none (milestone M1, M6, M8) · Updated: 2026-12-21

## Summary
The lifter (xboxrecomp's Python tools: `xbe_parser`, `disasm`, `func_id`, `abi_analysis`, `recomp`) runs on Python 3 and
uses Capstone for x86 disassembly. Development uses a repo-local `.venv`; the launcher downloads a pinned Python and
Capstone itself.

## Where
- Dev: `.venv` at the repo root (Python 3.14.7, capstone 5.0.7 per `../toolchain/`). Run from `xboxrecomp/`:
  `../.venv/Scripts/python -m tools.<step>` (CLAUDE.md; allow-listed).
- Setup, Windows: embeddable Python `https://www.python.org/ftp/python/3.14.7/python-3.14.7-embed-amd64.zip`, SHA-256
  `d297e5ff019966817ad8502465176139f2d3d840fa4ed84b13bed399a6ab1f15`; Capstone
  `capstone-5.0.9-py3-none-win_amd64.whl`, SHA-256 `732cedbbb56d42e723f14d7af6387f1454194a820b4b96b56d1e53f865ef85d0`
  (`setup/main.zig` `python_dl`, `capstone_dl`).
- Setup, Linux: python-build-standalone `cpython-3.14.7+20260929-x86_64-unknown-linux-gnu-install_only_stripped.tar.gz`,
  SHA-256 `da5357f47b1d9c8d4c439004d463d893ef688a44c27438a62b47073d26d1377e`; Capstone manylinux wheel 5.0.9, SHA-256
  `273fd8d747d2e35c88f91450be51a603ecfaafb00d96d9f315dcb8689c86193e`.
- Setup flow: `setup/main.zig` step "Download Python and Capstone", then "Translate the game code to C" runs the lifter.
  Windows writes `python314._pth` with `python314.zip`, `.`, `Lib\site-packages` and the `xboxrecomp` path.
- Files that use it: `setup/main.zig`, `xboxrecomp/tools/` (the lifter), `README.md`.

## Details
- Why: the original roadmap "Decisions": "The Python lifter stays as it is. The GUI fetches embeddable Python and Capstone, pinned by
  hash." the original roadmap M0 asked for "Python 3.12 with `pip install capstone`"; `../toolchain/zig-and-python-env.md` says "Not 3.12; capstone is ctypes-based so
  the version does not matter."
- Added: fcdf8f2 (M6, setup exe). Linux downloads added in ae837d8 ("Add the Linux launcher and release it beside the exe").
- Gotcha: embeddable Python ignores the environment and reads `sys.path` from `python314._pth`; setup writes it. The
  Linux build is a whole Python that runs from its folder; `-m` finds the toolkit from the working folder.
- Lift timing on the dev machine: lift 231 s (disasm 189 s) on the launcher's first run (`../launcher/`).
- Version mismatch to know about: the dev `.venv` has capstone 5.0.7, the downloaded wheel is 5.0.9. Both are recorded in
  the sources above; the lifter does not pin the dev one.

## Open
- Why `.venv` has capstone 5.0.7 while setup downloads 5.0.9: not recorded.
