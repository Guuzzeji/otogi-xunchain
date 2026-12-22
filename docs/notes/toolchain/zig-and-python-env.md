# Zig 0.17 and Python environment for the toolchain

Area: toolchain · Status: reference · Issues: none
Stages: none (milestone M0) · Updated: 2026-12-21

## Summary
Zig 0.17.0 and the repo-local Python `.venv` are the two tools the lifter and build depend on. Zig 0.17 dropped `@cImport`.

## Where
- Host: `build.zig`: C files are linked through `b.addTranslateC` or `extern fn` declarations, not `@cImport`.
- Python: `.venv/` at the repo root (uv managed); the lifter runs as `../.venv/Scripts/python -m tools.<step>` from `xboxrecomp/`.

## Details
- Zig 0.17.0 (winget `zig.zig`). `@cImport` is gone in 0.17; use `b.addTranslateC` or plain `extern fn` declarations.
- Python: repo-local `.venv` (uv, Python 3.14.7, capstone 5.0.7). Not 3.12; capstone is ctypes-based so the version does not matter.

## Open
- Zig is not on PATH in the shell; see `CLAUDE.md` for the path prefix.
