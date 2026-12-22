# Cheats tab addresses: story stage, status, player, inventories (F1 Cheats tab)

Area: ui · Status: reference · Issues: none · Stages: m005, m007 · Updated: 2026-12-21

## Summary
The F1 Cheats tab writes guest memory at fixed addresses taken from the lifted code. The table lists each address, and what the warp, give-all, money, god mode and infinite magic cheats were tested with.

## Where
- Host: `src/cheats.zig` (the addresses, `scales_read`, the Cheats tab).
- Host: `src/debug_menu.zig` (Cheats tab UI).
- Guest addresses are static (from the lifted code in `src/recomp/gen/`, not in git).

## Details
- Cheats tab (`src/cheats.zig`; addresses from the lifted code, all static): story stage `0x13DAC08`, all-stages flag `0x13DAC04`, stage order `0x1B98A0`, stage records `0x1D2C88` (0x3C each, +0x18 bit 0 cleared), exit request `0x1D80EC` (-1 none, 1 hub), status `0x13DA270` (level, +0x18 exp, +0x1C money, +0x24 max life), player object `0x13C91D0` (HP f32 `0x13D8BA8`, shown HP `+4`, max i32 `+8`; magic f32 `0x13D8BB4`, max `+4`), inventories (16-byte entries, +8 owned/quantity): weapons `0x13DA4C8` count `0x13DAAD0`, magic `0x13DA170`/`0x13DA8C8`, accessories `0x13DA2C0`/`0x13DA4C0`, items `0x13DA8D0`/`0x13DA8CC`. Stages are chips (the 29 of the stage order), draw and fog distance are steppers over `logic.distances` (ImGui had sliders, 0.25 to 8).
- Warp sets the story stage and requests exit 1; the hub then opens on that stage. Tested: stage 1 to m005 (the hub's Next Stage loaded `map\m005`), and again on RmlUi from m007 (GL backend). Give-all, max money, god mode and infinite magic tested in stage 1.

## Open
- Nothing recorded here.
