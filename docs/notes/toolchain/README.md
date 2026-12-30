# Toolchain notes

Zig, Python, the lifter pipeline, game data, and the CI, release and versioning workflows.

- [zig-and-python-env.md](zig-and-python-env.md): Zig 0.17 and the repo-local Python `.venv`.
- [xboxrecomp-windows-build.md](xboxrecomp-windows-build.md): xboxrecomp compiles under zig cc; link stubs for another game's symbols.
- [game-data-and-xbe.md](game-data-and-xbe.md): default.xbe SHA-1, ISO unpacking, XBE header values.
- [rea-xbe-analysis.md](rea-xbe-analysis.md): why REA cannot open XBE on Windows and the M3 options.
- [lift-pipeline.md](lift-pipeline.md): the lifter commands and the recomp result.
- [disasm-text-only-flag.md](disasm-text-only-flag.md): why `--text-only` drops functions the game calls.
- [lift-untranslated-instructions.md](lift-untranslated-instructions.md): the 78 untranslated instructions and which ones matter.
- [versions-and-releases.md](versions-and-releases.md): where the version and build_info come from; changelog rules.
- [ci-and-pr-checks.md](ci-and-pr-checks.md): ci.yml and pr.yml checks, and the nightly pre-release.
- [release-workflow.md](release-workflow.md): the manual release run, auto bump from PR boxes, and what it publishes.
- [test-harness.md](test-harness.md): `RECOMP_HARNESS`: step the game from a Python script, silent, the same every run.
- [performance-tests.md](performance-tests.md): `frame_log`, heatmaps of where the game is slow, and comparing two builds.
