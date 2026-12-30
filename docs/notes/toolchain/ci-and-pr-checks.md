# CI and PR checks: ci.yml and pr.yml

Area: toolchain · Status: reference · Issues: none
Stages: none · Updated: 2026-12-30

## Summary
`ci.yml` builds setup and runs tests on every push and PR. `pr.yml` fails a PR unless exactly one Release box is ticked, and unless it is none, a changelog entry exists. After a push to main, `ci.yml` also publishes the `nightly` pre-release.

## Where
- `.github/workflows/ci.yml`: changelog check, `zig build setup`, `zig build test`, setup artifact, `nightly` job.
- `.github/workflows/pr.yml`: Release box check.
- `.github/pull_request_template.md`: the Release boxes (major, minor, patch, none).

## Details
- GitHub Actions (github.com/Guuzzeji/otogi-xunchain):
  - `ci.yml` on push to main and on pull requests: changelog has a section for the current version, `zig build setup`,
    `zig build test`, setup exe as an artifact. The game itself is not built (it needs the lifted C from a disc).
  - `pr.yml` on pull requests (and body edits): exactly one box ticked under "Release" in the PR body
    (`.github/pull_request_template.md`: major, minor, patch, none), and unless none, an entry under Unreleased.
  - Merged branches: the repo setting "Automatically delete head branches" is on since 2026-12-30, so the remote branch goes
    with the merge, also on the website. `gh pr merge --delete-branch` would delete the local one too.
  - Demos: the `pr` skill attaches video and screenshots with `gh pr create --attach` (seen in gh 2.100); none are in git.
  - Nightly: the `nightly` job of `ci.yml`, on pushes to main only, after both launchers built, passed the tests and
    the baseline check. It deletes and recreates one pre-release, tag `nightly`
    (https://github.com/Guuzzeji/otogi-xunchain/releases/tag/nightly), with the Unreleased changelog as notes. A run
    whose commit is no longer main's head skips publishing. If the publish fails halfway, re-run the job.
    - Downloads are `otogi-xunchain-v<last release>-nightly-<commit>.exe` and `...-linux-x86_64.tar.gz`, plus the bare
      names (see `release-workflow.md`).
    - Normal releases are unaffected: `releases/latest` and the launcher (`r.prerelease` in `setup/main.zig`) skip
      pre-releases, and `release.yml` looks only at `v*` tags. One rolling tag because the launcher reads only the
      first page of the releases list.
    - A nightly has the last release's version; the commit in the launcher's footer tells builds apart. It offers the
      next normal release as an update.

## Open
- A newer launcher put over an install by hand does not rebuild the game: the `.stamps` say every step is done
  (`Ctx.done`, `setup/main.zig`). Testers run it with `--rebuild <folder>`; the nightly's notes say how.
- See `release-workflow.md` for what the release job does with these boxes.
