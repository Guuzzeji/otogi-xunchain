# Metrics overlay: frame rate and timing text in a screen corner

Area: ui · Status: fixed · Issues: PR #30 (never released; replaced) · Stages: none · Updated: 2026-12-21

## Summary
`metrics` in settings.ini shows see-through frame rate and timing text in one corner while playing. It replaced the older `fps_counter` setting from PR #30.

## Where
- Host: `src/ui.cpp` (context 0, `#metrics`, `ui.frame` corner box).
- Host: `src/debug_menu.zig` `sampleRates` (numbers, half-second window).
- Document: `src/ui/debug.rml` (`Metrics while playing` chips).
- Settings: `metrics`, `metrics_corner`.

## Fix
Commit `8c3217b` (Move the game's menus to RmlUi; drop Dear ImGui; add a metrics overlay). Its message: "fps_counter becomes metrics (off, frame rate, full) and metrics_corner: see-through text in a corner while playing, also set from the F1 menu." The overlay is drawn in context 0:
```cpp
+// metrics overlay is shown, so context 0 is just that corner of the window,
```

## Details
- `metrics` in settings.ini: 0 off, 1 shown frames per second, 2 also the average and worst time between shown frames, the game's own steps a second, its work per step (guest ms, as `RECOMP_FPS` logs it) and draws per step, the backend, the window size and the internal scale. `metrics_corner`: 0 top right, 1 top left, 2 bottom right, 3 bottom left. Both live, from the settings page, the F1 Render tab or `logs\cheat`.
- See-through text with an outline (RmlUi `font-effect: outline`), no panel, in context 0 (`#metrics`), scaled with the window height. It takes no input and never holds the game. Its numbers come from `debug_menu.sampleRates` over half a second, so its markup changes twice a second (`ui_set` skips the same text). It replaces PR #30's `fps_counter` (never released).
- With the F1 menu open at the top left, the overlay in that corner draws over it.

## Open
- Nothing recorded here.
