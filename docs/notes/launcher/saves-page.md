# Saves page: UDATA save folders and SaveMeta.xbx

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
Saves live in %LOCALAPPDATA%\Otogi\UDATA, one folder per save; Back up copies that UDATA folder.

## Where
- `setup/main.zig`: the saves list and backup code.
- `setup/main.zig`: `SaveMeta.xbx` (UTF-16) parsing and the `UDATA` folder handling.

## Details
Saves: `%LOCALAPPDATA%\Otogi\UDATA\46530002\<id>\`, one folder per save; `SaveMeta.xbx` is UTF-16 with
`Name=OTOGI01 LV02 00:02`; `game.xsv` marks a game save, `map.xsv` a stage's data. Back up copies `UDATA`.
