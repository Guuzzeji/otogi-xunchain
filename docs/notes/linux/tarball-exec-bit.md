# Linux launcher loses its exec bit on download (tar.gz)

Area: linux · Status: fixed · Issues: PR #53 · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
A browser download and the Actions artifact zip both drop the exec bit, so players had to `chmod +x` the Linux
launcher. The release now also ships a `.tar.gz`, which keeps the bit.

## Symptom
Players downloading the Linux launcher had to run `chmod +x` before it would start.

## Where
- `.github/workflows/ci.yml` and `.github/workflows/release.yml`: "Pack the launcher" step.
- `setup/main.zig` `asset_name`: the bare file, still used by self-update.

## Fix
Commit `f7d11c4` (Ship the Linux launcher as a .tar.gz too, so no chmod +x is needed): the Linux job packs the
launcher into a tarball while the exec bit is still set.
```yaml
      # Players download the .tar.gz: a tarball keeps the exec bit, which a browser download and the artifact zip drop.
      # The bare file stays for the launcher's self-update (asset_name in setup/main.zig), which sets the bit itself.
      - name: Pack the launcher
        run: tar -czf zig-out/bin/otogi-xunchain-linux-x86_64.tar.gz --owner=0 --group=0 -C zig-out/bin otogi-xunchain-linux-x86_64
```

## Details
- Release asset (2026-12-21): a browser download, like the actions artifact zip, drops the exec bit, so players had to `chmod +x`. The release now also has `otogi-xunchain-linux-x86_64.tar.gz`, packed in the Linux job while the bit is set; Dolphin's **Extract here** keeps it, and a double-click starts the launcher after KDE's one "launch this file?" prompt. The bare file stays: launchers already out there self-update from `asset_name`, and `swapIn` sets the bit itself. Checked on the SteamOS VM: Extract here, double-click, Launch, Build the game with the defaults.
