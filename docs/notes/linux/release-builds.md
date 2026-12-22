# Linux launcher release builds (debian:trixie)

Area: linux · Status: reference · Issues: PR #38 · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
The Linux launcher is built in a `debian:trixie` container so its glibc is the oldest the launcher needs. The same
job runs in CI and in the release workflow.

## Where
- `.github/workflows/ci.yml` and `.github/workflows/release.yml`: the `linux` job (`container: debian:trixie`).

## Fix
Commit `ae837d8` (Add the Linux launcher and release it beside the exe): the Linux job runs in `debian:trixie`.
```yaml
  # Debian 13: the oldest common distro with SDL3 (3.2) and so the oldest glibc the
  # Linux launcher asks for. git before checkout: setup embeds `git archive HEAD`.
  linux:
    runs-on: ubuntu-latest
    container: debian:trixie
    steps:
      - run: apt-get update && apt-get install -y --no-install-recommends git ca-certificates xz-utils libsdl3-dev libegl-dev libgles-dev
```

## Details
- Release: Linux launchers are built in `debian:trixie` (the oldest common distro with SDL3, so its glibc 2.41 is the floor), in CI and in `release.yml`. The release's version commit and tag go to both build jobs as a git bundle and are pushed only once both launchers built and passed the tests.
The release's version commit and tag reach both build jobs as a bundle (same commit, `ae837d8`):
```yaml
          git bundle create release.bundle main "v$new"
...
          git fetch ../release/release.bundle "refs/tags/$v:refs/tags/$v"
```
