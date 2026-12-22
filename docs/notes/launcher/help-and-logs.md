# Help & logs page: log viewer, bug reports, discussions

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
The Help page shows the game's log and setup's log, opens bug reports and discussions on GitHub, and copies the log to the clipboard for reports.

## Where
- `setup/main.zig`: log viewer (`setup.log`, `otogi.log`), report and discussion links.
- `setup/main.zig` `machine()`: the text for the report; `onclick="url"` allow-list.

## Fix
Commit `0b607f3` (Add Help & logs to the launcher: log viewer, bug reports, discussions):
```zig
const keep = 96 * 1024; // ponytail: the tail only; Copy and Open file have it all
```

## Details
The log starts with support info: setup commit, Windows build, CPU, RAM, GPU (DXGI adapter), ISO path and size,
install folder and free space; each step line carries its start time. The UI has Copy log (whole file to the
clipboard) and Open log file.

Help & logs: a viewer for `<out>\otogi.log` (the game opens it with FILE_SHARE_READ, so it can be read while the
game runs) and `<out>\setup.log`: the last 96 KB, re-read each second while the page is open, 400 lines shown.
Report opens `issues/new?labels=bug&body=...` (version and `machine()`: Windows, CPU, RAM, GPU) and copies the whole
log to the clipboard, since a URL cannot carry a file. Questions go to Discussions. `onclick="url"` opens only
`https://github.com/` links.
