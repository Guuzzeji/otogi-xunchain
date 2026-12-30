# Field of view setting (`fov`)

Area: core-game · Status: fixed · Issues: #60 · Stages: none · Updated: 2026-12-29

## Summary
`fov` multiplies the stage projection's vertical field of view (1 to 1.4), capped under 150 degrees. The cull planes are built separately and get the same factor (see Details, 2026-12-29).

## Where
- Guest: `0x1E6910` (the view matrix the sphere test `sub_000167B0` uses); `sub_00016A80` (builds the cull planes).
- Host: `src/manual.zig` (`D3DXMatrixPerspectiveFovLH` widescreen path); the `fov` settings entry was added in `029f21d`.
- Settings / env: `fov` (1, 1.1, 1.2, 1.3, 1.4).

## Fix
Commit `029f21d` (Add field of view, camera speed and mouse camera settings):
```zig
.{ .key = "fov", .label = "Field of view", .kind = .chips, .live = true, .tab = .graphics, .opts = &.{ .{ .v = "1", .label = "Original" }, .{ .v = "1.1", .label = "+10%" }, .{ .v = "1.2", .label = "+20%" }, .{ .v = "1.3", .label = "+30%" }, .{ .v = "1.4", .label = "+40%" } } },
```

## Details
- Field of view (`fov`, 1 to 1.4): the stage projections (the widescreen ones) get `fovy` times it, capped under
  150 degrees. An earlier version of this note said the cull planes come from
  the view-projection matrix and so widen with it. That was wrong.
- 2026-12-29: the cull planes are built by `sub_00016A80(fov, ratio, near, far, &campos)`, called once from the
  stage camera `sub_000428A0` with the game's own fov (`0x1E6818`) and 4:3 ratio. It sees neither the widened
  aspect nor this setting, so objects in the outer part of the view are culled, more with a higher `fov` (#60).
  Fixed the same day by wrapping `sub_00016A80` in `src/manual.zig`: see `../game-runtime/playtest-steam-deck-2026-12-22.md`.
