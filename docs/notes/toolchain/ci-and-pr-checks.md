# CI and PR checks: ci.yml and pr.yml

Area: toolchain · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
`ci.yml` builds setup and runs tests on every push and PR. `pr.yml` fails a PR unless exactly one Release box is ticked, and unless it is none, a changelog entry exists.

## Where
- `.github/workflows/ci.yml`: changelog check, `zig build setup`, `zig build test`, setup artifact.
- `.github/workflows/pr.yml`: Release box check.
- `.github/pull_request_template.md`: the Release boxes (major, minor, patch, none).

## Details
- GitHub Actions (github.com/Guuzzeji/otogi-xunchain):
  - `ci.yml` on push to main and on pull requests: changelog has a section for the current version, `zig build setup`,
    `zig build test`, setup exe as an artifact. The game itself is not built (it needs the lifted C from a disc).
  - `pr.yml` on pull requests (and body edits): exactly one box ticked under "Release" in the PR body
    (`.github/pull_request_template.md`: major, minor, patch, none), and unless none, an entry under Unreleased.

## Open
- See `release-workflow.md` for what the release job does with these boxes.
