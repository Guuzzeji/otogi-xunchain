# Release workflow: manual run, auto bump from PR boxes, publish

Area: toolchain · Status: fixed · Issues: none
Stages: none · Updated: 2026-12-29

## Summary
`release.yml` runs only by hand. With bump "auto" it takes the biggest Release box ticked in PRs merged since the last tag, dates the changelog, tags, builds setup and publishes the GitHub release.

## Where
- `.github/workflows/release.yml`: the `auto` bump block, `concurrency: release`, the publish steps.
- `CHANGELOG.md`: `## [Unreleased]` is moved into a dated section by the run.
- `build.zig.zon`: `.version` is bumped by the run.

## Fix
Commit `c2a5ce8` (Release only when run by hand; bump by the biggest box since the last tag):
```yaml
if [ "$BUMP" = auto ]; then
  last=$(git describe --tags --abbrev=0 --match 'v*')
  since=$(git log -1 --format=%cI "$last")
  bodies=$(gh pr list --state merged --base main --search "merged:>$since" --limit 200 --json body --jq '.[].body')
  boxes=$(tr -d '\r' <<< "$bodies" | grep -oiE '^\s*- \[x\] (major|minor|patch)' | tr A-Z a-z || true)
  case "$boxes" in
    *major*) BUMP=major ;;
    *minor*) BUMP=minor ;;
    *patch*) BUMP=patch ;;
    *) echo "Nothing to release: no PR merged since $last ticked major, minor or patch"; exit 0 ;;
  esac
  echo "Bump from PRs merged since $last: $BUMP"
fi
```

## Details
- `release.yml` only by hand (Actions > Release > Run workflow), so several merged PRs ship as one release. Bump
  "auto" (the default) reads the bodies of PRs merged into main since the last tag (`gh pr list --search merged:>`
  the tag commit's time) and takes the biggest ticked box, major > minor > patch; if every box was none it releases
  nothing. It then moves Unreleased into a dated section, commits "Release vX.Y.Z" to main, tags, builds setup,
  pushes, and publishes a release with `otogi-xunchain.exe` (`otogi-xunchain-setup.exe` up to v0.8.0), the font's
  OFL text, `THIRD-PARTY-NOTICES.txt` (RmlUi, FreeType), and that changelog section as notes. A chosen bump
  overrides auto; "none" releases the current version as it is. Runs are serialized (`concurrency: release`); if a
  merge lands during a build the push fails, and re-running the job bumps again.
  It used to run on every merged PR, which released #19 to #25 as six versions in one night.
- Asset names: `otogi-xunchain-vX.Y.Z.exe`, `...-windows-x64.zip`, `otogi-xunchain-vX.Y.Z-linux-x86_64.tar.gz` and `....AppImage` (`.github/pack.sh`) are what people download
  (since 2026-12-29). `otogi-xunchain.exe` and `otogi-xunchain-linux-x86_64` must stay beside them, labelled as
  self-update files: launchers match those names exactly (`asset_name`, `setup/main.zig`). The program inside the
  tarball keeps its bare name, and the install folder's copy is always the bare name (`installSelf`).

## Tested
- The bump and changelog shell and the box parser were dry-run locally on scratch copies.
