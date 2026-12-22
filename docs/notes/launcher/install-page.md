# Install page: Status, Build and Log tabs; build state; Uninstall

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
Install has Status, Build and Log tabs that follow the build's state, Stop as its own command, and Uninstall behind Manage the install.

## Where
- `setup/main.zig`: `Ui.inst_tab`, `Ui.installState`, `Ui.manage`, `removeGame` (own thread), `Ui.remover`.
- `setup/ui/launcher.rml`: `#page-install` with classes `t-status`, `t-build`, `t-log`.
- On launch after a build: the launcher copies itself to `<out>\otogi-xunchain.exe` (`setup/main.zig`).

## Fix
Commit `d44295e` (Give Install tabs: Status, Build and Log):
```zig
    inst_tab: InstallTab = .build,
...
        return if (u.inst_tab == .status and u.installState(busy) == .setup) .build else u.inst_tab;
```

Commit `7eda03f` (Say the game is installed on Install; add Uninstall behind Manage):
```zig
    u.remover = std.Thread.spawn(.{}, removeGame, .{u.io}) catch blk: {
...
fn removeGame(io: Io) void {
```

## Details
Install has three tabs, like Settings (mouse, or LB/RB inside the page): Status, Build, Log (`Ui.inst_tab`; class
t-status / t-build / t-log on `#page-install`). Status shows the build's state (`Ui.installState`: building, done,
failed; class too) and is hidden before any build (setup). When the state changes the tab follows (a build
starting or failing shows Status; nothing built shows Build) and the focus goes into the new tab; otherwise the
player moves freely, so a stray "Build again..." is one tab away from undone. A failure also shows the log under
Status. Building is never stopped by Build: Stop is its own command ("stop"), pressed twice. Done says "go to
Play" and hides Open folder, Build again and Uninstall behind "Manage the install" (`Ui.manage`). Uninstall
(`removeGame`, on its own thread) deletes only build.zig's installed files, `game\` and `build\`; the launcher,
settings.ini, logs and saves stay, and settings.ini keeps the launcher's folder the install folder. The path
fields show only on "Type the paths instead".

After a build the launcher copies itself to `<out>\otogi-xunchain.exe`. Started from a folder that has `otogi.exe`,
`game\default.xbe` or `build\.stamps`, it takes that folder as the install folder; anywhere else, `<exe dir>\Otogi`.
