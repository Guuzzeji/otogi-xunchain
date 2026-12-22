# Game data: default.xbe identity, ISO unpacking and XBE header

Area: toolchain · Status: reference · Issues: none
Stages: none (milestone M0) · Updated: 2026-12-21

## Summary
The disc's `default.xbe` is identified by SHA-1 and size, and the ISO is unpacked by a Zig port of the toolkit's xdvdfs reader, so no Python is needed for that step.

## Where
- Host: `src/xiso.zig`: Zig port of the toolkit's xdvdfs.py; `zig build unpack -- <iso> game`.
- Game files: `game/` (gitignored): `game/default.xbe`, unpacked from the ISO.

## Details
- `default.xbe` SHA-1 `abf12bb66fcbd9f694c223419a2309c1a5f72293`, 1,921,024 bytes, sector 1714694.
- ISO unpacked with `zig build unpack -- <iso> game` (`src/xiso.zig`, Zig port of the toolkit's xdvdfs.py): 1577 files, 2.2 GB.
- XBE header confirmed: base 0x10000, entry 0x000E43B7, kernel thunk 0x00173DE0 (115 entries), title ID 0x46530002, 12 sections.
