# XDK symbols, REA export and the ANGLE dependency

Area: renderer · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
Tooling the renderer depends on: the XDK symbol dump for D3D names, the PE wrapper REA opens, and the pinned ANGLE build.

## Where
- `build.zig.zon`: pins the ANGLE zip; `zig build` installs its 4 DLLs beside the exe.
- `zig build pe` (`src/xbe_to_pe.zig`): wraps the XBE for REA.
- `analysis/xbsymbol/xbsymbol.txt`: generated XDK symbol dump (gitignored under `analysis/`).

## Details
- XDK symbols: `XbSymbolDatabaseCLI.exe game/default.xbe -e > analysis/xbsymbol/xbsymbol.txt` (CLI from the Sneak King
  toolkit; allowed in `.claude/settings.local.json`). It names every D3D entry point and `D3D_g_RenderState` `0x104F30`,
  `D3D_g_DeferredTextureState` `0x104D30`, `D3D_g_pDevice` `0x1051C8`. Render-state indices match XDK 5849.
- REA: `zig build pe -- game/default.xbe analysis/rea/default_flat.exe` wraps the XBE in a PE32 that REA's Ghidra opens
  at the XBE's own addresses (port of Sneak King's `xbe_to_pe.py`).
- ANGLE: `build.zig.zon` pins Sneak King's `angle-feebf60` zip (SHA-256 `ca896706...c5d7`); `zig build` installs the
  4 DLLs beside the exe. Zig unpacks it into `zig-pkg/` (gitignored).
