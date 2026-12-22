# Field of view setting (`fov`)

Area: core-game · Status: fixed · Issues: none · Stages: none · Updated: 2026-12-21

## Summary
`fov` multiplies the stage projection's vertical field of view (1 to 1.4), capped under 150 degrees. Culling follows because the frustum planes come from the view-projection matrix.

## Where
- Guest: `0x1E6910` (view-projection matrix, built after the projection).
- Host: `src/manual.zig` (`D3DXMatrixPerspectiveFovLH` widescreen path); the `fov` settings entry was added in `029f21d`.
- Settings / env: `fov` (1, 1.1, 1.2, 1.3, 1.4).

## Fix
Commit `029f21d` (Add field of view, camera speed and mouse camera settings):
```zig
.{ .key = "fov", .label = "Field of view", .kind = .chips, .live = true, .tab = .graphics, .opts = &.{ .{ .v = "1", .label = "Original" }, .{ .v = "1.1", .label = "+10%" }, .{ .v = "1.2", .label = "+20%" }, .{ .v = "1.3", .label = "+30%" }, .{ .v = "1.4", .label = "+40%" } } },
```

## Details
- Field of view (`fov`, 1 to 1.4): the stage projections (the widescreen ones) get `fovy` times it, capped under
  150 degrees. The frustum test's planes come from the view-projection matrix (`0x1E6910`, built after the
  projection), so culling widens with it, as with widescreen.
