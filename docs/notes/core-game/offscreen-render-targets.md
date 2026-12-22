# Offscreen render targets (GL texture + FBO keyed by guest Data)

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M4) · Updated: 2026-12-21

## Summary
Each offscreen render target is a GL texture plus FBO keyed by its guest Data. A texture with the same Data samples it. Needed for the movie draw path; no depth buffer on these targets yet.

## Where
- Host: `src/gl_hle.zig` (`target_fbo`, offscreen target handling, Swap rotates the back-buffer Data).
- Guest: `0x1067D4` (surface the device sets first).
- Commit: `c7def0e` (M4 (part): input, saves, attract movie, map meshes and fog).

## Fix
Commit `c7def0e` (M4 (part): input, saves, attract movie, map meshes and fog):
```zig
var target_fbo: gl.GLuint = 0; // the back buffer's fbo, or an offscreen target's
/// An offscreen render target, kept on the GPU. A texture whose Data is the
// ponytail: no depth buffer on offscreen targets; add one when a title draws 3D into one
```

## Details
- Offscreen render targets: each is a GL texture + FBO keyed by its Data; a texture with the same Data samples it.
  The back buffer is the surface the device sets first (`0x1067D4`; Swap rotates its Data). The old device+0x1A14
  read was garbage on 5455.

## Open
- No depth buffer on offscreen targets; add one when a title draws 3D into one.
