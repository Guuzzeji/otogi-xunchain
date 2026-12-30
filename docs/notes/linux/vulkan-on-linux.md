# Vulkan on Linux and SteamOS: there is none; the wrong backend label; Zink as the way in

Area: linux · Status: fixed (label and setting row) / open (a Vulkan option) · Issues: discussion #62
Stages: Forbidden Mansion (the Zink run) · Updated: 2026-12-30

## Summary
On Linux the game draws with the system's OpenGL ES (Mesa); `gfx` and `RECOMP_GFX` do nothing there. The metrics
overlay and the settings pages said otherwise and were fixed. The game does run on Vulkan through Mesa's Zink with
one environment variable and no code change (checked in WSL); a real Steam Deck has not been tried.

## Symptom
- Discussion #62: MangoHud on Linux shows OpenGL; the player asked whether Vulkan could work.
- The full metrics overlay (`metrics = 2`) said "Direct3D 11" on Linux, or "Vulkan" with `gfx = vulkan`.
- The launcher's Settings and the F10 page showed a "Graphics backend" row (Direct3D 11 / Vulkan / OpenGL) on Linux
  that changed nothing.

## Where
- Host: `src/gl_hle.zig` `glInit`: off Windows, `sdlContext` (SDL, EGL, GL ES 3.0); `angleContext`, the only reader of
  `RECOMP_GFX` for drawing, is Windows only.
- Host: `src/debug_menu.zig` `metricsText`: the overlay's backend name.
- Launcher and F10 page: `setup/logic.zig` `tabRows` (both call it), `windowsOnly`.
- Settings / env: `gfx`, `RECOMP_GFX`; Mesa's `MESA_LOADER_DRIVER_OVERRIDE`, `LIBGL_ALWAYS_SOFTWARE`.

## Cause
`metricsText` named the backend from `RECOMP_GFX` alone (default "d3d11") with no check of the OS, and the `gfx`
row of `logic.known` had no platform condition.

## Fix
Commit `d416cae` (Say OpenGL ES on Linux; hide the Windows-only graphics backend setting there):
```zig
// src/debug_menu.zig, metricsText
const backend = if (!host.windows) "OpenGL ES" else if (std.ascii.eqlIgnoreCase(gfx, "vulkan")) "Vulkan" else ...

// setup/logic.zig
fn windowsOnly(key: []const u8) bool {
    return @import("builtin").os.tag != .windows and std.mem.eql(u8, key, "gfx");
}
// tabRows
for (es) |e| if (tabOf(e.key) == tab and !isBinding(e.key) and !windowsOnly(e.key)) try rows.append(gpa, e);
```
`settings.ini`'s comment for `gfx` says it is for Windows. The line stays in the file on Linux; it is only not shown.

## Tested
- Windows 11: `zig build test` passes. `zig build` compiled the Zig code; the link failed on six `sub_*` symbols
  because `src/recomp/gen` on this PC was lifted for the test-harness branch (its `seeds/manual.h`), not for this change.
- Linux (WSL2 Ubuntu): `setup/logic.zig`'s tests cross-compiled (`zig test -target x86_64-linux-musl`) and run in
  WSL: 20 of 20, with the new "the graphics backend row is Windows only".
- Not run: the Linux game and launcher with the change (the overlay text on screen, the settings page without the row).

## Details: Vulkan through Zink (2026-12-30)
Zink is Mesa's OpenGL driver that draws with Vulkan. It takes the place of the GPU's own GL driver (radeonsi on the
Deck) under the same EGL and GL ES the game already uses, as ANGLE does on Windows.

- SteamOS 3.8.14 (the QEMU VM, build 20260707.10) has it: `mesa 25.3.0` with `/usr/lib/dri/zink_dri.so` and Zink
  inside `libgallium-25.3.0.so`, and `vulkan-radeon 26.0.0_devel` (RADV, the Deck's Vulkan driver). No `vulkan-swrast`
  (lavapipe), so the VM, which has no GPU, cannot run Zink.
- WSL2 Ubuntu (Mesa 26.0.8, lavapipe as the only Vulkan device): `MESA_LOADER_DRIVER_OVERRIDE=zink LIBGL_ALWAYS_SOFTWARE=1`
  gives `[GL] zink Vulkan 1.4(llvmpipe ...), OpenGL ES 3.2 Mesa 26.0.8`. `LIBGL_ALWAYS_SOFTWARE=1` is only for a
  software Vulkan device; without it Zink says "failed to choose pdev". A real GPU needs only the first variable.
- The game on it: the harness build already in WSL (`~/otogi-harness`, 2026-12-29), New Game into Forbidden Mansion,
  90 ticks with the stick up, 1,315 ticks in all, once on Mesa's GL (llvmpipe) and once on Zink. The game state hash
  was the same (`2d06800538d394c2`) and the frame shot (`logs/drawlog`) differed by 0.004 of 255 a channel on
  average, no channel by more than 8. 13 s and 12 s. `GL_EXT_depth_clamp`, S3TC, anisotropic filtering and
  `EGL_ANDROID_blob_cache` are all there on Zink.
- To try on a Deck today, no build needed: start the launcher with `MESA_LOADER_DRIVER_OVERRIDE=zink` in front (in
  Steam: launch options `MESA_LOADER_DRIVER_OVERRIDE=zink %command%`). `otogi.log`'s `[GL]` line says "zink" if it took.

Other ways to Vulkan, not tried:
- ANGLE built for Linux with its Vulkan backend, shipped beside the game as on Windows. The pinned ANGLE zip is
  Windows only, so it needs a Linux ANGLE build to make and host, `build.zig` linking it in place of the system's
  GL ES, and SDL told to load it (`SDL_HINT_EGL_LIBRARY`, `SDL_EGL_SetAttributeCallbacks` for the platform type).
  Same translator as Windows, and it would work on NVIDIA's own driver, where Zink does not apply.
- The Windows build under Proton with `gfx = vulkan`: Vulkan, but not native.
- A renderer written for Vulkan in place of `src/gl_hle.zig`: a rewrite.

## Open
- Zink on a real Steam Deck: does it start (desktop mode and Game Mode under gamescope), what MangoHud shows, and
  is it faster or slower than radeonsi. Nothing here measures speed on a GPU.
- A setting for it (Linux: `gfx = vulkan` sets `MESA_LOADER_DRIVER_OVERRIDE=zink` before `SDL_Init`, falling back to
  GL ES if the context fails) is not written; the row would come back on Linux with its own two choices.
