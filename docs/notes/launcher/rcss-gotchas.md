# RCSS gotchas in RmlUi (what does not work)

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
Things that failed in RmlUi's RCSS and the workaround that held: no default styles, shorthand-only animation, no box-shadow transition, and masks instead of black overlays on JPEGs.

## Where
- `setup/ui/theme.rcss`: where these rules are applied.
- `setup/ui/launcher.rml`: markup that needed the wrapper element.
- `OTOGI_UI_LOG=<file>`: RmlUi warnings are written there (`setup/window.cpp`).

## Details
RCSS learned the hard way: no default styles at all (div/p need `display: block`); text inside a flex row needs a
wrapper element; `animation-delay`/`-duration` are not properties, only the `animation` shorthand (`9s 2.5s
linear-in-out infinite rise`); box-shadow cannot transition; a JPEG drawn on black is opaque, so the logo band
fades out over Raikoh with `mask-image` rather than a black overlay on top. `OTOGI_UI_LOG=<file>` writes RmlUi's
warnings (bad markup, unknown properties) there.
