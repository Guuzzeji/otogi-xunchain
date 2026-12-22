# Launcher look: the game's art, gold on ink, fonts

Area: launcher · Status: reference · Issues: none
Stages: none · Updated: 2026-12-21

## Summary
The launcher is styled from the game's own menu art with gold edges on warm ink, Shippori Mincho B1 for headings, and crimson only for PLAY.

## Where
- `setup/assets/art/`: the bundled game art (`title.png`, `raikoh.png`, `brush.png`).
- `setup/assets/ShipporiMinchoB1-Bold.ttf`, `setup/assets/OFL-ShipporiMinchoB1.txt`: the font and its licence.
- `setup/ui/theme.rcss`: colours and animations.

## Details
Look: the game's own menu art, bundled (`setup/assets/art/`, ripped from the disc to JPEG/PNG, loaded through WIC):
the `title.dds` logo on brocade fading to `fe_end00` Raikoh in the header, `fe_bg03A` red waves as the backdrop (dropped by the launcher),
the `fe_lo000` red brush stroke under the Build button and the running step. Dark panels with gold edges, light
text, steps left and log right. Shippori Mincho B1 Bold (OFL, subset to 130 KB with fontTools); Segoe UI and
Consolas come from Windows. Bundling the art is an owner's-choice exception to the no-game-data rule.

Look: gold (#d4a84b, #f2cd6e) on warm ink, crimson only for PLAY, which "breathes" (a background-color
animation) while focused. Pages fade and rise in (`animation` on `.page.shown`, so it restarts each time a page
is shown); toasts and the version list slide; the tile lifts with a `transform` transition.
