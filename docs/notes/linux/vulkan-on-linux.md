# Vulkan on Linux and SteamOS: Mesa's Zink behind `gfx = vulkan`, and the wrong backend label

Area: linux · Status: fixed (label and setting row); the Vulkan setting is untested on a real GPU · Issues: discussion #62
Stages: title screen, Forbidden Mansion (the Zink runs) · Updated: 2026-12-30

## Summary
On Linux the game draws with the system's OpenGL ES (Mesa); there is no ANGLE. The metrics overlay and the settings
pages showed Windows's backends there and were fixed. `gfx = vulkan` now makes Mesa draw that OpenGL ES with Vulkan,
through its Zink driver, and falls back to OpenGL ES when Zink does not come up. Checked in WSL on a software
Vulkan driver; a real GPU and a real Steam Deck have not been tried.

## Symptom
- Discussion #62: MangoHud on Linux shows OpenGL; the player asked whether Vulkan could work.
- The full metrics overlay (`metrics = 2`) said "Direct3D 11" on Linux, or "Vulkan" with `gfx = vulkan`.
- The launcher's Settings and the F10 page showed a "Graphics backend" row (Direct3D 11 / Vulkan / OpenGL) on Linux
  that changed nothing.

## Where
- Host: `src/gl_hle.zig` `glInit`: off Windows, `sdlWindow` and `sdlContext` (SDL, EGL, GL ES 3.0); `angleContext`
  is Windows only. `glInit` reads `RECOMP_GFX` for Zink; `onZink` says whether Zink is what draws.
- Host: `src/debug_menu.zig` `metricsText`: the overlay's backend name.
- Launcher and F10 page: `setup/logic.zig` `tabRows` (both call it), `shown`, and the `gfx` row of `base_known`.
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
That commit hid the row on Linux. The next one brought it back with Linux's own choices and made `gfx = vulkan` work:

Commit `05daf08` (Add Vulkan on Linux through Mesa's Zink (gfx = vulkan)):
```zig
// src/gl_hle.zig, glInit. Mesa reads this when SDL opens the display, so before SDL_Init.
const zink = !host.windows and if (std.c.getenv("RECOMP_GFX")) |g| std.ascii.eqlIgnoreCase(std.mem.span(g), "vulkan") else false;
if (zink) host.setEnv("MESA_LOADER_DRIVER_OVERRIDE", "zink");
...
window = sdlWindow();
// Zink needs a Vulkan driver. Without one Mesa fails, or draws on the
// CPU without a word: either way, start again on the GPU's GL driver.
if (zink and (window == null or !onZink())) {
    std.debug.print("[GL] gfx = vulkan: no Vulkan through Mesa's Zink here ({s}); using OpenGL ES\n", ...);
    if (window) |w| { _ = sdl.SDL_GL_DestroyContext(sdl.SDL_GL_GetCurrentContext()); sdl.SDL_DestroyWindow(w); }
    sdl.SDL_QuitSubSystem(sdl.SDL_INIT_VIDEO); // Mesa picks its driver again with the next display
    host.setEnv("MESA_LOADER_DRIVER_OVERRIDE", "");
    window = if (sdl.SDL_InitSubSystem(sdl.SDL_INIT_VIDEO)) sdlWindow() else null;
}

pub fn onZink() bool { // the renderer's name starts "zink Vulkan 1.4(..."
    return std.mem.indexOf(u8, std.mem.span(@as([*:0]const u8, gl.glGetString(gl.GL_RENDERER))), "zink") != null;
}

// src/debug_menu.zig, metricsText
const backend = if (!host.windows) (if (gl_hle.onZink()) "Vulkan (Zink)" else "OpenGL ES") else ...

// setup/logic.zig: the row's choices by system, and the file's Windows default shown as Linux's first choice
.opts = if (windows) &.{ d3d11, vulkan, gl } else &.{ .{ .v = "gl", .label = "OpenGL ES" }, .{ .v = "vulkan", .label = "Vulkan (Zink)" } },
fn shown(e: Entry) Entry {
    var r = e;
    if (!windows and std.mem.eql(u8, e.key, "gfx") and !std.mem.eql(u8, e.value, "vulkan")) r.value = "gl";
    return r;
}
```
- The overlay goes by the renderer's name, not by the setting, so it is right after a fallback, and when a player
  sets `MESA_LOADER_DRIVER_OVERRIDE=zink` themselves.
- SDL's GL attributes go back to their defaults when the video subsystem restarts, so `sdlWindow` sets them each time.
- `gfx` is not `live`: both settings pages say "applies after restart".
- On NVIDIA's own driver Mesa is not in use and the variable does nothing: the game makes its window twice, says
  the line above and draws with NVIDIA's OpenGL ES.

## Tested
All on Windows 11 and WSL2 Ubuntu (Mesa 26.0.8, SDL 3.4.2, WSLg), 2026-12-30.
- `zig build test` passes on both. `setup/logic.zig`'s tests built for Linux and run in WSL, 20 of 20, with "the
  graphics backend row has each system's own choices": the row's value and the page's markup (the two Linux chips,
  no chip for "d3d11").
- The Linux game (`zig build` in WSL), to the title screen with `RECOMP_METRICS=2` and a frame shot, `otogi.log`'s
  `[GL]` lines for each case:

  | Run with | Came up on | Overlay |
  |---|---|---|
  | `RECOMP_GFX=vulkan LIBGL_ALWAYS_SOFTWARE=1` | `zink Vulkan 1.4(llvmpipe ...)`: Zink on lavapipe | Vulkan (Zink) |
  | `RECOMP_GFX=vulkan` (WSLg has no DRI3, Mesa quietly gives llvmpipe) | fallback line, then `llvmpipe` | OpenGL ES |
  | the same with `VK_DRIVER_FILES=/nonexistent` (no Vulkan driver at all: "Could not initialize EGL") | fallback line, then `llvmpipe` | OpenGL ES |
  | `RECOMP_GFX=vulkan GALLIUM_DRIVER=d3d12` (WSL's GPU driver wins over the override) | fallback line, then `D3D12 (AMD Radeon RX 6700 XT)` | OpenGL ES |
  | nothing set | `llvmpipe`, no fallback line | OpenGL ES |
- The WSL build used the lifted C of an earlier main with `sub_00016A80` renamed to `sub_00016A80_gen` by hand, as
  the lifter does for the one function main's `seeds/manual.h` wraps since then. The Linux launcher builds
  (`zig build setup`).
- Not run: the Windows game with the change (it compiles; the link fails on six `sub_*` symbols because
  `src/recomp/gen` on the dev PC was lifted for the test-harness branch). Zink on a real GPU. The SteamOS VM (no
  Vulkan device, so it can only take the fallback). The settings pages on Linux were not looked at on screen.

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
- A build without the setting can still be tried on a Deck: start the launcher with `MESA_LOADER_DRIVER_OVERRIDE=zink`
  in front (in Steam: launch options `MESA_LOADER_DRIVER_OVERRIDE=zink %command%`). `otogi.log`'s `[GL]` line says
  "zink" if it took.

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
- The shader disk cache with Zink on a GPU: `EGL_ANDROID_blob_cache` is there; what it saves is not measured.
