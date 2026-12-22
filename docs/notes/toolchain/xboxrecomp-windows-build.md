# xboxrecomp builds under zig cc on Windows, with link stubs for another game's symbols

Area: toolchain · Status: fixed · Issues: none
Stages: none (milestone M0) · Updated: 2026-12-21

## Summary
The vendored toolkit's C compiles unpatched under `zig cc` for `x86_64-windows-gnu`. One toolkit file needs stub symbols from another game, provided in `src/main.zig`.

## Where
- Host: `src/main.zig`: `g_suppress_present`, `g_fe_cursor`, `fe_menu_get_pb_state` (stubs).
- Toolkit: `xboxrecomp/` `nv2a_pb_replay.c` (references the symbols above).

## Fix
Commit `e74a418` (M0: zig build spike, Zig XDVDFS unpacker, notes):
```zig
// Referenced by xboxrecomp's nv2a_pb_replay.c (another game's frontend hooks); unused by Otogi.
export var g_suppress_present: c_int = 0;
export var g_fe_cursor: c_int = 0;
export fn fe_menu_get_pb_state() c_int {
    return 0;
}
```

## Details
- All 61 Windows toolkit C files build under `zig cc` (`x86_64-windows-gnu`) with no toolkit patches.
- xboxrecomp's `nv2a_pb_replay.c` references another game's symbols (`g_suppress_present`, `g_fe_cursor`, `fe_menu_get_pb_state`); stubbed in `src/main.zig`.
