# CI and PR checks: ci.yml and pr.yml

Area: toolchain · Status: reference · Issues: none
Stages: none · Updated: 2026-12-30

## Summary
`ci.yml` builds setup and runs tests on every push to main and PR that touches a file a build could read. `pr.yml` fails a PR unless exactly one Release box is ticked, and unless it is none, a changelog entry exists. After a push to main, `ci.yml` also publishes the `nightly` pre-release.

## Where
- `.github/workflows/ci.yml`: changelog check, `zig build setup-ui`, `zig build setup test -Dui-lib=...`, setup artifact, `nightly` job.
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
    (https://github.com/Guuzzeji/otogi-xunchain/releases/tag/nightly), with the Unreleased changelog as notes. A newer
    push to main cancels the older run, so only the newest build publishes. If the publish fails halfway, re-run the job.
    - Downloads are `otogi-xunchain-v<last release>-nightly-<commit>.exe` and `...-linux-x86_64.tar.gz`, plus the bare
      names (see `release-workflow.md`). Since `.github/pack.sh`, also a `.zip` and an AppImage. A PR's are in its run's "packages" artifact.
    - Normal releases are unaffected: `releases/latest` and the launcher (`r.prerelease` in `setup/main.zig`) skip
      pre-releases, and `release.yml` looks only at `v*` tags. One rolling tag because the launcher reads only the
      first page of the releases list.
    - A nightly has the last release's version; the commit in the launcher's footer tells builds apart. It offers the
      next normal release as an update.

### What keeps CI short (2026-12-30)
- `paths-ignore` in `ci.yml` skips changes only to `docs/`, `tests/`, `.claude/`, `README.md`, `CLAUDE.md`, `.mcp.json`
  and the issue, discussion and PR templates. It is a list of what to skip, not of what to build, so a new folder
  builds by default. If a build or test starts reading one of these, take it off the list.
- `concurrency` cancels a PR's (or main's) older run when a newer one starts.
- Zig 0.17's cache knows a C or C++ source by size, inode and mtime (`hashFromMetadata`, `lib/std/Build/Cache.zig`),
  headers and Zig files by content. A fresh checkout or unpacked package has new ones, so all 235 of the launcher's
  C++ files, and Zig's own libc++ and mingw files after Zig is unpacked again, were compiled every run although
  `mlugg/setup-zig` restored its 500 MB cache. Same folder, new commit: 1 object, 17 s; all files touched: 235, 58 s.
  Keeping the mtimes (`cp -a`) did not help.
- So CI does not keep Zig's cache. It keeps the finished C++ library (`zig build setup-ui`, `launcherModule` in
  `build.zig`) and `zig-pkg/`, keyed by the hash of `build.zig`, `build.zig.zon`, `setup/*.cpp`, `setup/*.h` and `ci.yml`,
  and links it with `-Dui-lib=<path>`. A new file the C++ includes from elsewhere must join that key.
- `release.yml` uses none of this: it builds everything from source.

## Open
- A newer launcher put over an install by hand does not rebuild the game: the `.stamps` say every step is done
  (`Ctx.done`, `setup/main.zig`). Testers run it with `--rebuild <folder>`; the nightly's notes say how.
- See `release-workflow.md` for what the release job does with these boxes.
