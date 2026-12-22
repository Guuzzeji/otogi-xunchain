# Notes

## Toolchain (M0)
- Zig 0.17.0 (winget `zig.zig`). `@cImport` is gone in 0.17; use `b.addTranslateC` or plain `extern fn` declarations.
- Python: repo-local `.venv` (uv, Python 3.14.7, capstone 5.0.7). Not 3.12; capstone is ctypes-based so the version does not matter.
- All 61 Windows toolkit C files build under `zig cc` (`x86_64-windows-gnu`) with no toolkit patches.
- xboxrecomp's `nv2a_pb_replay.c` references another game's symbols (`g_suppress_present`, `g_fe_cursor`, `fe_menu_get_pb_state`); stubbed in `src/main.zig`.

## Game data
- `default.xbe` SHA-1 `abf12bb66fcbd9f694c223419a2309c1a5f72293`, 1,921,024 bytes, sector 1714694.
- ISO unpacked with `zig build unpack -- <iso> game` (`src/xiso.zig`, Zig port of the toolkit's xdvdfs.py): 1577 files, 2.2 GB.
- XBE header confirmed: base 0x10000, entry 0x000E43B7, kernel thunk 0x00173DE0 (115 entries), title ID 0x46530002, 12 sections.

## REA
- REA on Windows cannot open XBE: Ghidra provider accepts only PE (and raw 6502); raw-binary x86 is rejected. Header was decoded by hand instead.
- For M3 static analysis use the ghidra-mcp server with an XBE loader, or a PE wrapper of the XBE.

## Lift (M1)
- Pipeline, run from `xboxrecomp/` with `../.venv/Scripts/python -m tools.<step>`:
  `xbe_parser ../game/default.xbe --json ../game/otogi_analysis.json`, `disasm ../game/default.xbe -v`,
  `func_id`, `abi_analysis`, `recomp ../game/default.xbe --all --split 250 --gen-dir ../src/recomp/gen`.
- Do not pass `--text-only` to disasm: Otogi's D3D/D3DX/XGRPH/DSOUND/XMV/XPP sections are code the game calls.
  Full run: 6231 functions (.text 4709, DSOUND 506, D3DX 430, D3D 289, XPP 198, XMV 71, XGRPH 28).
  `--text-only` reports 5067 in .text; the full run drops ~360 of those. Worth checking if M2 hits missing functions.
- recomp: 6232/6232 translated, 0 failed, ~720k lines in 25 files (29 MB). Builds under `zig cc` in ~30 s.
- 78 untranslated instructions (20 mnemonics). The lifter emits `recomp_unimpl()` for each, so any that run are logged.
  Classified by containing function:
  - Data lifted as code, never called: `sub_00155118` (100 KB in XMV) and `sub_00154FE0` (daa/aaa/das/aas/clts/lldt/lsl).
  - Jump-table bytes after a final `jmp`, so unreachable: `sub_000CF460`, `sub_000EB0D0`, `sub_0011620A`, `sub_0011D415`.
  - Real, harmless as no-ops: `cli`/`sti` in `sub_000E5E7D`, `wbinvd` in `sub_000FFAB0` (D3D).
  - Real, needs an override in M2: `sub_000E88E4` does `sgdt` and a far jump (writes a GDT entry).

## Boot (M2)
- Re-lift after changing `seeds/manual.h` (replaced and wrapped functions; see its header):
  `recomp ../game/default.xbe --all --split 250 --gen-dir ../src/recomp/gen --exclude-manual ../seeds/manual.h` (~40 s).
  Overrides live in `src/manual.zig` and `src/gl_hle.zig` as `export fn sub_XXXXXXXX`.
- `build.zig` sets `sanitize_c = .off`: Zig Debug enables UBSan for C, and its alignment check fires on 4-byte-aligned guest structs.
- Log: `otogi.log` beside the exe, i.e. in the working directory (stdout and stderr); `log = 0` in settings.ini turns it off. Watchdog: `RECOMP_WATCHDOG_SECS=N` prints guest regs and stack.
- Fixes, in boot order:
  1. `sub_000E571D` (XAPI DVD media check) returns success. Cert+0x1D8 bit 0 asks for the security sector (READ DVD STRUCTURE), which an ISO lacks; it retried 5x and rebooted to the dashboard.
  2. `RECOMP_ASYNC_IO` on by default (`main.zig`). The stream loader `sub_0007BDD0` reads overlapped and only fills the byte count on ERROR_IO_PENDING; a synchronous completion read as 0 bytes, E_FAIL, and the disc-error loop `sub_000137D0`.
  3. `sub_000FA2A0` (D3D BlockOnTime): GPU semaphore (device+0x30) points at the fence counter (device+0x2C), so every fence reads as done. Device pointer is at `0x1051C8`.
  4. `RECOMP_VBLANK` on by default; vblank interrupts come from the toolkit tick (~40 Hz, 600 in 15 s).
  5. `sub_000C81A0` (per-frame XMV step) returns "movie ended". XMV's clock (`sub_00146D25`) stays 0 until its decode/audio pipeline starts the clock, so it would Sleep(2) forever. M4 replaces this.
  6. XAPI input HLE: XInitDevices `sub_0016E924`, XGetDevices `E929`, XGetDeviceChanges `E94B`, XInputOpen `EA1A`, XInputClose `EA70`,
     XInputGetCapabilities `EA7C`, XInputGetState `EC54`, XInputSetState `ECC7` (`0x16DB4C` = gamepad type). They feed
     `usb_gamepad_report` (host pads through SDL3, keyboard, `RECOMP_PAD_SCRIPT`). Port 0 only; it "arrives" on the first
     XGetDeviceChanges, as on hardware. XAPI's own USB stack hung, then crashed in `sub_000DB930`, on the toolkit OHCI model.
  7. `RECOMP_AC97_READY` on by default. Without DirectSound the game never starts its sound-stream worker
     (`sub_00072DA0`, started through vtable `0x18432C`+4), and the main menu spins in `0x78037` waiting on it.
- Dirty disc (issue #14). Every streamed read goes through `sub_0007BEF0` (read at offset; a 2 KB bounce buffer
  `sub_00070980` for an unaligned head and tail) and `sub_0007BDD0` (one aligned read; E_FAIL at once unless the
  buffer is 4-byte aligned and offset/length are 2048 multiples; a failed read is retried until 15 s after
  `sub_0007BD80` stamped `0x13C260C`). Any failure calls vtable `0x175D74`+0xC8 of the object at `0x13C25F8`,
  i.e. the disc-error loop `0x40600` -> `sub_000137D0`, on the reading thread: the main thread shows a black
  screen with the message (seen); a stream thread would draw it over a menu that keeps going (the issue's
  screenshot, not seen here). The text is `menu.msg`
  id 0x1770 (entries: u16 id, u16 group, u32 byte offset, u32; UTF-16 text).
  The files are opened `FILE_FLAG_OVERLAPPED | FILE_FLAG_NO_BUFFERING`. The toolkit passed NO_BUFFERING on to
  Windows, which then enforces the host disk's rules: offset/length in its sector size, buffer aligned to its
  driver's alignment mask. Otogi reads into 16-byte-aligned heap buffers (e.g. `0x01DAB7F0`, `0x0131A7B0`,
  moving as the heap churns) at 2048 offsets. This PC's NVMe asks 4 bytes (buffer+1 fails with error 87,
  +4 works), so it never failed here, and 15 save-list round trips did not show it; a disk that asks 32
  bytes, or 4096-byte sectors, fails whenever the heap hands out such a buffer. Simulating a 32-byte rule on
  these reads gave the message at once. `kernel_file.c` now opens without NO_BUFFERING (POSIX never used
  O_DIRECT).
- Exit check passes: `RECOMP_PAD_SCRIPT=2000:start,4000:start,7000:a,9000:a,...` reaches stage m000
  (`map\m000\map.dat`, `chr\c000.dat`); 70 s, no crash. Idle (no input) runs the title/attract loop.
- Missing on disc too (the game probes them): `sfx\s000_00.dds` etc., `media\distortion.dds`.
- Unhandled but harmless so far: `cli`/`sti` at `0x00171BA5`/`0x00171BB6` (XPP USB code).

## Renderer (M3)
- XDK symbols: `XbSymbolDatabaseCLI.exe game/default.xbe -e > analysis/xbsymbol/xbsymbol.txt` (CLI from the Sneak King
  toolkit; allowed in `.claude/settings.local.json`). It names every D3D entry point and `D3D_g_RenderState` `0x104F30`,
  `D3D_g_DeferredTextureState` `0x104D30`, `D3D_g_pDevice` `0x1051C8`. Render-state indices match XDK 5849.
- REA: `zig build pe -- game/default.xbe analysis/rea/default_flat.exe` wraps the XBE in a PE32 that REA's Ghidra opens
  at the XBE's own addresses (port of Sneak King's `xbe_to_pe.py`).
- ANGLE: `build.zig.zon` pins Sneak King's `angle-feebf60` zip (SHA-256 `ca896706...c5d7`); `zig build` installs the
  4 DLLs beside the exe. Zig unpacks it into `zig-pkg/` (gitignored).
- `src/gl_hle.zig` (GL side) and `src/d3d.zig` (guest side) port Sneak King's `gl_hle.c`/`d3d_hle_shared.h`:
  wrapped setters mirror state, draws/Clear/Swap are done in GL ES 3, GLSL is generated per state key.
- Otogi-specific:
  - Most 2D is drawn by the title itself between `BeginPush`/`EndPush`: `SET_BEGIN_END` + `INLINE_ARRAY` quads in the
    current FVF. `EndPush` decodes them.
  - Text and several effects use pixel shaders (register combiners); `CreatePixelShader` keeps each
    `D3DPIXELSHADERDEF`, translated to GLSL after the toolkit's `nv2a_combiner.c`.
  - Every menu frame `CopyRects` copies the back buffer into a 640x480 linear ARGB texture (a desaturate/tint post
    effect draws it back). The back buffer is GPU-only: the copy is a GPU blit into a host target the texture then samples,
    read back into guest memory only when the game locks the surface (see Render thread under Draw cost).
  - `SetViewport` passes 0x7FFFFFFF for "the whole target"; clamped to 640x480 as D3D does.
  - Swap is held to 60 Hz: nothing else paces it, and the title otherwise runs ~1000 fps.
  - A8 textures read RGB as 1 (as xemu); `G8B8` maps as xemu does.
- Debug knobs: `RECOMP_SHOT=<frame>,...` writes `logs\frame_N.bmp`; `RECOMP_GL_DRAWLOG=<frame>` logs that frame's draws;
  `RECOMP_GL_DUMP=1` prints each pixel-shader program's GLSL. `RECOMP_SCALE` (1-4, default 2), `RECOMP_GFX`.
- Known gaps: palettes (P8 reads white), fixed-function lighting (SetLight not identified for 5455), bump/dot texture
  modes sample as 2D, CopyRects downsamples by nearest. Neither palettes nor fixed-function lighting is used by Otogi:
  the disc's 3219 DDS textures are DXT1/3/5 and A8R8G8B8 (its DDS loader `0x41D90` is the only palette path), and all
  FVF draws are pre-transformed (lighting is done in vertex programs). Each logs a line once if it ever shows up.

## Playable (M4)
- Frame rate: CreateDevice (`0x159D0`) asks for `FullScreen_PresentationInterval` 0x80000002 (every second vblank,
  at once when late) and the game steps once per frame, so Swap is held to 30 Hz on a vblank grid. Holding 60 ran
  the game at twice its speed. `zig build` defaults to `-Doptimize=fast`: the Debug renderer could not keep up.
  `RECOMP_FPS=1` prints presents per second every 5 s.
- Input: pads and keyboard through SDL3 (`src/input.zig`, below). The game reads its pad in `0x44060`: `(raw + 0.5) / 32767.5`,
  a 40% dead zone per axis, buttons pressed above 0x1E. Controls (Options > Controller Config, Type A): LT lock-on,
  RT dash, A jump, B small attack, X spell, Y great attack. `src/pad.zig` adapts a modern pad: LB/RB also press
  LT/RT (Otogi does not use Black/White), the right stick is inverted on both axes (Otogi orbits the camera;
  `RECOMP_CAM_INVERT=0` keeps it; `RECOMP_CAM_INVERT_Y=1` flips the vertical back, issue #17) and starts at the game's 40% past a 15% host dead zone. Rumble goes to the host
  pad (`XInputSetState`, motors at feedback+66; `SDL_RumbleGamepad` on the host).
- Camera speed and mouse camera (Discussion #40; `cam_speed`, `mouse_camera`): `0x44060(pads)` (the stage loop
  passes `0x1120FB8`; 0 means `0x1387108`) fills a 0xDC-byte record per port: XInput sticks i16 at +10 (LX LY RX
  RY), the same as floats past the dead zone at +20. `0x2FBA1` merges the ports into `0x1120E90` (each axis the
  one pushed furthest; floats at `0x1120EA4`) and `sub_00090390` hands the right stick's floats to the input
  history (`sub_0008FFD0`, a 256-frame ring at `[0x13D9960] & 0xFF`) unclamped. The floats set how fast the camera
  turns; it turns only while the i16 stick is pushed too, and swings back behind Raikoh when let go (the game's
  own camera; there is no free look to keep). `manual.zig` wraps `0x44060` and `input.camera` scales port 0's
  right-stick floats by `cam_speed`, past full throw. Measured in m001 with a 1 s full push (eye `0x1386AB4`
  logged every 5 game frames): about 88 degrees at 1x, 220 at 3x. The mouse adds its travel since the last
  read (`mouse_k` = 0.04 per count, signs as `pad.camSign` gives the stick) and pushes the i16 to full that way.
  SDL relative mouse mode holds the pointer while no menu is open (`input.poll`); its buttons press B, LT, Y, X
  and RT (`mouse_map`) in `xbox_InputGetState`.
- Field of view (`fov`, 1 to 1.4): the stage projections (the widescreen ones) get `fovy` times it, capped under
  150 degrees. The frustum test's planes come from the view-projection matrix (`0x1E6910`, built after the
  projection), so culling widens with it, as with widescreen.
- SDL3 is the window, its events and the pads; nothing else. ANGLE still draws (the window is made without SDL's GL
  flag and EGL gets its HWND from `SDL_PROP_WINDOW_WIN32_HWND_POINTER`), XAudio2 still plays. The prebuilt
  `SDL3.dll` is pinned in `build.zig.zon` like ANGLE. All SDL calls are on the render thread, which calls
  `SDL_SetMainReady` itself; that is fine on Windows and not on macOS.
  - `src/input.zig` replaces the toolkit's `input/xinput_device.c` (left out of the build, not edited) and exports
    the same five `xbox_Input*` functions, so `usb_gamepad_report` is unchanged. Before this the pad was XInput
    slot 0 only, and the keyboard was dead: nothing called `xbox_InputKeySet` and `RECOMP_KEYBOARD` was never set
    (issue #8). Now `main.zig` sets it, and key events map SDL scancodes to the Windows key codes of the
    toolkit's key map.
  - Every host pad plays the one guest pad (`pad.merge`: buttons OR-ed, each axis from the pad pushing it
    furthest). That removes the "which slot" question, and a pad that shows up twice (the real one plus a
    DS4Windows or Steam Input copy) does no harm. The render thread polls after each event pump; the game
    thread reads the last state under a lock.
  - Fullscreen is `SDL_SetWindowFullscreenMode`: no mode = borderless, a mode (the desktop's or
    `RECOMP_RESOLUTION`) = exclusive, which SDL minimizes on focus loss. `fr_step` is recomputed when the window
    changes monitor or the monitor changes mode, and takes fractional rates (59.94).
  - While the debug menu wants the keyboard, key presses stay out of the game; releases always go through.
- Audio: already worked through the emulated APU and XAudio2 (`RECOMP_AC97_READY`); title music and movie sound play.
- Saves: `xbox_path_init("game", "%LOCALAPPDATA%\Otogi")`. Create, list (with thumbnail) and load were tested.
- Movie: `otogi_us_promo.xmv` is the attract-mode trailer (title idle ~25 s), not an intro. `sub_000C81A0` now runs the
  lifted body (`RECOMP_NO_MOVIE=1` skips). It decodes to a YUY2 texture and draws it with `DrawVerticesUP` into an
  X8R8G8B8 render target, then draws that target to the screen. Needed:
  - `DrawVerticesUP` (`0xF8F80`) replaced; YUY2/UYVY textures decoded (BT.601, as xemu).
  - Offscreen render targets: each is a GL texture + FBO keyed by its Data; a texture with the same Data samples it.
    The back buffer is the surface the device sets first (`0x1067D4`; Swap rotates its Data). The old device+0x1A14
    read was garbage on 5455.
- Map meshes are recorded once at load (`BeginPushBuffer`, setters, `DrawIndexedVertices`, `EndPushBuffer`) and played
  every frame with `RunPushBuffer(pb, fixup)` (`0x254E0`). Draws are replaced, so the guest pushbuffer has no draws.
  `gl_hle.zig` records the calls on the host (state snapshot per draw; constants as pushbuffer addresses, which the
  fixup rewrites) and replays them in `RunPushBuffer`. This brought back the ground, cliffs and sky.
- Fog: with `FOGTABLEMODE` NONE the vertex program's `oFog.x` is the factor itself (Otogi writes `1 - z/70000` from
  c158); NaN reads as no fog (character shaders get c158 = -inf,NaN). A pixel shader without a final combiner gets
  D3D's default one, which applies fog. `GL_EXT_depth_clamp` is on (the NV2A clamps depth rather than clipping).
- Debug: `touch logs\drawlog` logs the next frame's draws (and clears, replays) and saves `logs\frame_N.bmp`.
- BUMPENVMAP (texture mode 6), used by the title-to-menu ripple: the previous stage's V8U8 texel read as signed
  (du, dv) even without COLORSIGN, turned by BUMPENVMAT and added to the coordinates (in texels for linear textures).
- Title ripple drew nothing (issue #16): the quad is pixel shader `ps 1DA8040` (stage 0 a point-sampled V8U8
  ripple, stage 1 BUMPENVMAP into the back buffer copy, BUMPENVMAT 8, stage 2 an A8 mask), colour
  `copy * c0 * 2`, alpha `c0.a(stage 1) * mask`. Its definition's constants are 0; the game sets them with
  SetPixelShaderConstant (FFFFE6E6, alpha fading out) and only the render state held them, so it was black
  with alpha 0 and the alpha test dropped it. Pixel shader constants now come from the render state's
  pixel shader block (words 0-54 from D3DRS_PSALPHAINPUTS0, a copy of the bound definition that
  SetPixelShaderConstant edits; checked equal to the definition for every other draw from title to m007).
  A recorded pushbuffer replays its draws with their recorded block, as with their recorded shader: the
  merge with live state otherwise mixed another shader's block in. It copies the back buffer before the
  frame clears, so it ripples the frame before: feedback, which smears it more each frame. Same on all
  three backends.
- CPU: the toolkit's `nv2a_ack_thread` (`xbox_memory_layout.c`) looped on `Sleep(0)` and held a core; it now sleeps
  1 ms (toolkit patch). Found with the sampler: `type nul > logs\sample` samples every thread for 3 s and logs the
  hot functions with the nearest return address into the exe. System DLL functions get names; code in the exe
  shows as its page address (SymFromAddr does not resolve it from the sampler, not yet looked into).
- Stage 1 playtest (2026-11-01): load, fight, kill, jump, pause menu, 30 fps throughout, sound plays.
- Gaps: a pushbuffer not recorded on the host (loaded from disc) draws nothing (none seen); BUMPENVMAP_LUM and the
  dot-product texture modes still sample as 2D (none seen).

## Enhancements (M5)
- `RECOMP_SCALE` (1-4, default 2) was already done in M3: back buffer, offscreen targets, viewport and clear rects scale.
- Widescreen (hor+, 16:9, default on; `RECOMP_WIDESCREEN=0` gives the original 4:3 image):
  - `sub_000E983E` is `D3DXMatrixPerspectiveFovLH(out, fovy, aspect, zn, zf)`. `manual.zig` widens a 4:3 aspect by 4/3
    and stamps `gl_hle.wide_frame`. The title screen's caller (`0xD09BF`) is left alone: its 3D logo belongs to a 4:3
    composition. Other callers: stage camera `0x1B86B`, `0x428FE`, `0x83F48`, `0x846A3`; `0xD4048` (aspect 1) stays.
  - The back buffer is 853x480 (times scale). 3D stretches across it only while a widened projection is in use
    (`wideNow`, in stages); otherwise 3D and narrow 2D (HUD, text) keep their 4:3 place in the middle.
  - 2D touching a screen edge (backgrounds, banners, tiled pictures, fades, letterbox bars, the SEGA white screen) is extended,
    not stretched (`extend2d`): its edge vertices move out to the buffer's edges with texture coordinates extrapolated,
    so tiled patterns carry on and a picture inside a full-screen layer (the title logo) keeps its shape. A
    picture with faded edges (the stage menu's bamboo preview) stays 4:3 with the pattern beneath it at the sides.
    Banner tiles (edge quads 16-256 px wide, a power of two; the menus draw their bands as 128 px tiles with clamped
    textures) repeat outward instead, as extrapolating a clamped tile only smears its edge texels.
  - A full-width `CopyRects` of the back buffer squeezes the whole wide buffer into its 640 columns. A full-width draw
    of such a copy (pause blur, menu desaturate) stretches back; a draw kept in the middle (the title logo's
    refraction) samples it remapped to its 4:3 position (`uploadTscale`, `u_tscale.zw` offset).
  - The movie (issue #9) stays 4:3 with black sides: extending its full-screen draw of the movie target
    (X8R8G8B8, filled from the YUY2 frame) only smeared the clamped edge columns into streaks. A target a
    YUY2/UYVY texture was drawn into in the last 30 frames is the movie target (`isMovie`); a draw sampling it
    (or a YUY2 texture itself) skips the edge rules. The trailer is the only XMV on the disc; cutscenes are in-engine.
    Filling 16:9 would mean cropping a quarter of its height.
  - Known: in the pause menu a full-width overlay's clamped texture edge darkens the left pillar a little. Cutscene
    letterbox bars are handled by the full-width rule but were not seen in a test run.
- Pad script that reaches stage 1 from boot: `RECOMP_PAD_SCRIPT=15000:start,18000:start,21000:a,23000:a,...,61000:a`
  (A every 2 s); add `70000:start` for the pause menu. `RECOMP_SHOT` frames ~1800 are in the stage.
- Pause blur: it copies the back buffer, downsamples the copy into a 320x240 target and draws that back. A target drawn
  from a back buffer copy counts as one (`addCopy`), so the blur stretches across instead of extending its edge.
- Frame interpolation (`RECOMP_FRAMERATE`, default the refresh rate of the window's monitor; 30 is off):
  the logic still steps once per 30 Hz frame. Each frame's draws and clears are recorded (state block, textures,
  shaders, vertex/index copies, vertex shader constants, transforms); the render thread draws the frame again at in-between
  times inside its slot with constants and transforms blended from the previous frame's matching draw (same
  shader/texture/stream/count, n-th occurrence), and shows the real frame at the slot's end (one frame of latency, and one for the hand-over).
  CPU-written vertices (particles, 2D) do not blend. `RECOMP_FPS=1` prints game and shown frames per second.
  Tested: 30 game / 60 and 120 shown in stage 1.
- The game reads `game\`, `settings.ini` and `logs\` from the working directory; when that has no
  `game\default.xbe` it switches to the exe's folder first (setup's Play starts it from elsewhere).
- Setup writes `settings.ini` beside otogi.exe: a header with the version and that version's CHANGELOG.md section,
  then the repo's `settings.ini` as the template (a comment per setting). Values already in the player's file are kept,
  unknown keys are carried over at the end. Settings: window, resolution, scale, widescreen, framerate, vsync, gfx, mist_depth, cam_invert, cam_invert_y, show_mouse,
  debug_menu, log.
- `settings.ini` (beside `game\`): each `key = value` line sets `RECOMP_<KEY>` unless the environment has it
  (`main.zig` `loadSettings`). The shipped file sets scale, widescreen, framerate, vsync and gfx.
- `RECOMP_VSYNC` (default on): `eglSwapInterval(1)`.
- Judder report (issue #1, 120 shown on an ultrawide, vsync off): in-betweens were due on an even grid of
  `30 * n` frames a second and blended for their place on it, but Swap only starts after the game's work, so the
  first one showed late (or not at all) with the picture for an earlier time; and a 144 Hz monitor got 120.
  Now each in-between is blended for the time it is shown at (`swapInterp`), at the monitor's own rate.
  Nothing can show while the game thread does its own work, so in-betweens show every second (third...) refresh
  when the work plus one replay takes longer than one: fewer frames, evenly spaced. Measured on the dev machine
  (RX 6700 XT, vsync off, `framerate = 120`, stage 1): work 22 ms, one replay 8 ms (1,440 draws). Before: 56 shown
  a second with 40 ms gaps (an in-between at 30 ms into the slot, the real frame 3 ms later). After: 30 shown,
  34 ms gaps, as nothing fits; menus (work 7 ms) show 60. `RECOMP_FPS=1` prints the longest gap and the work time.
  More frames in a stage need less work a frame, or the replays on a second thread while the game runs.
  With the render thread (below) it is that thread that schedules them (`renderThread`), and what one in-between
  costs to draw (`fr_pass_ms`), not the game's work, decides the spacing: the same opening shows 137 of 144.
- Stuck at 30 shown (issues #15, #1): `fr_pass_ms` was measured only inside the loop it gates. One slow pass
  (about 200 ms: a program compiling as the pause menu opens) lifted the average past what fits between two game
  frames, the loop stopped, and nothing lowered the average again until a restart. Now a sample counts as one game
  frame at most and the average falls while no in-between runs (`pacer.zig`); the log says when they go off and on.
  Forcing the average to 30 ms brings them back within five game frames.
- Flicker report (2026-11-01): a probe reading nine points of the window after every shown frame (title, menus,
  stage, combat, 95 s at 120 Hz, vsync off) found no black frames except the game's own cut at stage start.
  Unexplained; vsync was added in case it was tearing.
- Gameplay flicker (fast movement): in-between frames lost the mist. The mist is dozens of sprite draws sharing
  shader, texture and buffer; matching them by occurrence paired the wrong sprites, and blending their constants
  scattered them. Draws now blend only when their key (shader, textures, stream, base, first vertex, count) is unique
  in both frames; repeated ones show the newer frame. A probe comparing each in-between frame with its neighbours
  (32x18 downsample) found 10 bad frames in a 25 s dash run before, 0 after; about half the draws blend.
- Stutter on trees and enemies (m000, 2026-11-14): the unblended half was every mesh drawn more than once (bamboo,
  enemies of one kind: 329 of 689 draws standing in m000), moving at 30 Hz inside a 60 Hz picture. Pairing them by
  nearest constants (an 8-number signature, the group's mean change taken out, the nearest 4 times nearer than the
  next) fixed standing still and left the trees jittering when the camera turned: a group whose count changed as one
  culled stayed unblended whole (100-220 draws a frame), and a turn changes each instance's rows by a different
  amount. What works: things that stand still keep some rows bit for bit that differ from one to the next (bamboo,
  program `1DA3E41`: rows 91-93 and 120-122 of 13 that differ), so `frameMatch` learns those rows per key and pairs
  by them, any count, any camera. That left the mist jittering (sprites of `1D94C21`, all moving): by the signature
  24-35 of 40 paired while the camera turned, and none where the count changed. The ones the rows do not name now
  take the previous draw nearest in up to 4 rows picked per key, each added while it sets the nearest previous draw
  further apart from the next (16 draws tried, every 4 frames); for the mist that picks its world matrix, rows
  120-122, which a camera turn leaves alone. Two as near count as one only with all constants equal: picking either
  of two sprites with the same alpha is how a one-row choice would scatter them. Running forward and turning in
  m000: 0 draws unblended most frames, else the ones new that frame. Draws with equal constants must get the same
  answer: blending one pass of the player's shadow volume and not the other drew streaks from player to shadow.
  Matching costs 0.1-0.2 ms at 260-690 draws, 1.1-1.3 ms at 1,400-2,200, in the frame's wait. Checked by eye on
  in-between frames of m000, m001, m003, m014, m020; not with the dash probe.
- The mesh cache counted an in-between replay as a mesh's second sighting, so with interpolation on every new mesh got
  buffers at once; it now waits for a later game frame.
- Mist sprites (vertex program `1D94C21`, additive, Z write off) come last in the frame; the game turns ZENABLE off
  for about a third of them, so those draw over the ground in front. `RECOMP_MIST_DEPTH` (default on) keeps the depth
  test for that program (microcode hash `A8A1DBCD`; `HostVs.hash` names programs across runs). The ZENABLE index
  (143) is right: StencilEnable 144 and ZBias 149 match the XbSymbol variables.
- Fire drawn as boxes (m013 torches, 2026-11-22): a flame is one sprite of `1D94C21` whose c159 is added to its UVs
  to pick one of 32 cells (64x128) in a 2048x128 sheet (UV = v3 + c159). In-between frames blended c159 with every
  other constant, so the quad showed the right half of one cell and the left half of the next, with a hard edge
  between them: a box, not a flame. Game frames were right, which is why draw-log captures (always a game frame)
  never showed it. c159 of that program now comes from the newer frame unblended. To see an in-between frame, replay
  the final pass with `fr_prev` at t = 0.5. Other programs that step through a sheet by a constant would need the same.
- Texture filtering (`texture_filter`, Discussion #45): 0 the game's own; 1 trilinear; 2 to 16 also anisotropic
  (`GL_EXT_texture_filter_anisotropic`, capped at the GPU's maximum). Applied
  in `applyStages` only to samplers the game gives a mip filter (D3D `mipfilter` != none), the world's textures:
  min filter `LINEAR_MIPMAP_LINEAR`, mag linear, the anisotropy. 2D (HUD, text, menus) has no mip filter and stays as
  the game set it. Every texture has `GL_TEXTURE_MAX_LEVEL` set to its levels, so mip filtering is safe on any. The
  value is part of the per-stage sampler key, so a change from the menu re-sets the samplers at the next draw.
  Seen in m001: the ground's grass stays sharp to the far wall at 16x, HUD and text unchanged.

## Stage fixes (after M6)
- In the Heavens (m027) white-out: the character after-image pass draws characters into a 640x480 target (fades it with a
  translucent quad each frame), switches back to the back buffer, then `CopyRects` that target into a linear texture and
  draws it over the screen blended and added. CopyRects only read the current target, so the copy was skipped and the
  texture kept last frame's full scene (the glow's back buffer copy uses the same texture); adding it back each frame ran
  away to white. CopyRects now reads any surface that has a host target. A target that widened 3D is drawn into counts
  as a wide copy, so its copy stretches across the 16:9 screen instead of being extended.
- Raikoh invisible in dash attacks (discussion #18; R with B or Y, all backends and frame rates, game frames too):
  during the move the game draws him only into a 640x480 after-image target (`0x80D62000`), set with the back
  buffer's own Z surface (`0x10681C`), then CopyRects it to `0x80AD5000` and draws that over the screen twice
  (alpha blended, then added); a black quad at alpha 0x40 into the target (no Z) each frame fades the trail.
  On the Xbox the target draws against the scene's depth, cleared with the back buffer; ours had its own depth
  buffer that nothing cleared (zero), so every character draw failed the depth test and only his shadow and the
  sword trail (drawn on the back buffer) showed. SetRenderTarget now starts such a target's depth and stencil
  from a copy of the back buffer's (a `copy` op with `depth`: scaled blit, the whole wide view when 3D is
  widened). The depth he draws there does not go back to the back buffer. He shows as a faint dark ghost, as the
  game's alpha (about 0.8 on the body) and the fade give; not compared with Xbox footage.
- Dash attacks dropping frames on D3D11 (issue #41; fine on gl): that depth copy was a scaled depth + stencil
  `glBlitFramebuffer`, which ANGLE's D3D11 backend does on the CPU (staging copies, mapped and converted: 6 ms
  each on the dev PC, once per shown pass, so 143 shown fell to 114 in m000); depth alone is a shader blit
  (0.01 ms). The stencil was not needed: draw log of a dash frame in m000 (stencil state added to the
  `[DRAW]` line for the run): shadow volumes on the back buffer (INCR/DECR), the shadow quad (NOTEQUAL 0),
  a stencil-only clear, then SetRenderTarget to the after-image target and Raikoh into it with stencil
  ALWAYS ref 1 REPLACE, mask F. So the target's starting stencil is the cleared 0 and nothing tests it.
- Still wrong there: back on the back buffer, the after-image is drawn twice through the stencil, EQUAL 1 and
  NOTEQUAL 1 (two FVF quads), i.e. masked by where Raikoh just drew. On the Xbox those 1s are in the shared Z
  surface; ours stay in the target's own buffer, so the back buffer reads 0: the EQUAL pass draws nothing and
  the NOTEQUAL pass draws everywhere. Likely why he is a faint ghost. Fixing it means the target and the back
  buffer sharing one depth-stencil buffer, i.e. the target at the back buffer's host size (853x480 times scale
  when widened) with the back buffer's viewport and edge rules; or replaying his draws into the back buffer's
  stencil with colour writes off. Not done; compare with Xbox footage first.
- Tower of Water (m007) waterfall: vertex program 0x1D93961 with fixed-function stage 0 (ripple texture x diffuse),
  added (SRCALPHA, ONE) as stacked strip layers, vertex fog: c158 = (-4e-6, 1), fog colour FFBCC7D7 (`0x18170`, table
  `0x20A3D8`); D3D's fog setup (`0xFC220`) for FOGTABLEMODE NONE is LINEAR (1, 1), and the final combiner
  (0x130C0300) lerps to the fog colour. The strips (triangle strips, 720 vertices, v 0 at each strip's top edge) wind
  both ways and the game leaves CULLMODE on, so culling here dropped about half of them: the shards. Drawn faithfully
  (cull off, the game's fog), the layers stack to flat white, unlike Xbox footage. So the draw (m007 is story stage 7,
  the stage's only fogged additive layer: fog key 2) gets our own shader instead, tuned by eye against that footage:
  cull off, premultiplied alpha blend, two layers of the ripple texture flowing down on a clock of our own (the game's
  scroll wraps at 1 and jumps if rescaled; the clock adds the part of a game frame an in-between frame is at, `fr_t`,
  so it flows at the shown frame rate), v mapped through a power (0.7) for falling water, whole-number u scales so the
  wrap round the tower is seamless; solid near the top of each strip, soft fine streaks lower, faded in over the top 5%
  and out over the lower half; no distance terms, so it looks the same close up.
- Waterfall retune (against footage at 1:03:43): the game's own maths without fog (texture x diffuse, added) is nearly
  invisible, texture x diffuse is near black and both alphas are 1. The ripple texture's rgb alone is white with dark
  veins: the grain the Xbox shows. So the shader draws pure white with alpha from that luminance, at 2x3 and 3x2.6
  repeats (the first tuning's 1x1 gave long cloth-like streaks), threshold -0.3..0.45 at the top (solid but for the
  darkest grain) to 0.15..0.95 at the bottom (mist). The first tuning's 15% fade-in, then solid white, showed as a
  bright band at each strip's top; 5% under the solid white of the strip above does not.
- Stretched waterfalls in The Green Cave (m009) and Golem's Ravine (m018, the same cave upside down, red)
  (issue #42): the replay leak again, through the deferred texture stage states. The falls are recorded map
  meshes, program 3D4A4D8D (guest 1D93961), fixed-function, four stages: stages 0 to 2 the ripple texture
  (256x256 A8R8G8B8, alpha all 255) on texture coordinates 0 to 2, stage 3 a white texture whose alpha is the
  foam (0 at the left and right edges); each stage BLENDTEXTUREALPHA(texture, current), alpha SELECTARG2
  (diffuse) then MODULATE with stage 3's; oTn = v(3+n) + c(63+n), four scrolls in v that the game wraps at 1;
  address WRAP. The recorder sets these stage states inside the recording to the values they already had at
  BeginPushBuffer (draw log: recorded address 1,1, base 1,1, live 3,3; recorded COLOROP 14, live 2 or 4), so
  the replay took the live ones: CLAMP left by an earlier draw (v runs -0.8 to 0.55 plus the scroll, so one row
  of the ripple texture smeared down each fall) and whatever COLOROP was live. On the console the recorded
  draw's lazy flush writes every stage state whose dirty flag is set into the pushbuffer. D3D__DirtyFlags is
  `0x104D28`: SetTextureStageStateNotInline (`0xF5D40`) and the title's inlined setters OR in 1 << stage for
  ADDRESSU to ALPHAKILL, 0x800 (combiners) for COLOROP to RESULTARG, 0x400 for TEXTURETRANSFORMFLAGS (table
  `0x173FD0`); later types write their methods at once. Our draws replace D3D's, so nothing cleared the
  flags: `draw` now takes and clears those bits (`d3d.takeTssDirty`), a recording keeps the ones its draws
  took (`PbDraw.dirty`), and the replay uses the recorded value of a stage state whose flag was set
  (`d3d.tssFlag`). Checked against Xbox footage (youtube OR9hfZnZQc8, 0:53:51 and 0:56:15): same streaky white
  falls; D3D11 and Vulkan; m018's opening shot.
- The same leak elsewhere, counted by logging each stage state word the dirty rule changes (recorded equal
  to the base, flag set, live different) while visiting stages: none in m000, m004, m008, m012; the water
  program's COLOROP/ALPHAOP and arguments in m002, m003, m005, m006, m020 (recorded BLENDTEXTUREALPHA, MODULATE
  or ADD per stage where the live state had MODULATE or DISABLE); address WRAP against a live CLAMP in m003,
  also on the ground program 1D93501. Seen: m006's sea was a flat grey sheet and now has its waves; the other
  views compared the same before and after. Issue #41's stretched textures in Palace of Gold (m004, v0.8) are
  not this: m004 draws the same with and without the rule (opening scene and the first hall), and already
  drew right on 0.13.
- Tower of Water's own waterfall shader is gone: it was built on that leak. Its two notes above describe the
  leaked state (MODULATE, CULLMODE on), not the material; the "shards" were the cull leak fixed for m009. With
  the recorded stage states the game's own maths (SRCALPHA/ONE, fog colour FFBCC7D7, cull off) match the
  footage of that longplay (0:44:34 to 0:44:44, 0:45:35): the sheets do stack to flat white panels close up,
  textured streaks where one layer shows. In-between frames: the water program's c159 to c162 (xy) blend the
  short way round the wrap (`frameReplay`), or the scroll would run backwards for one game frame at each wrap.
- Forbidden Mansion (m001, story stage 1, "stage 2" to players) path flipping between grass and a hard-edged
  dirt square as the camera turned (issue #14): the ground is a grass base (pushbuffer drawing texture 34)
  with detail chunks and two dirt/grass overlay layers (textures 77, 80) on top, all vertex program
  `1D93501` / pixel shader `1E91DA0` (t0/t1 mixed by `oT3.w` = v3.z, 7 combiners). The map recorder
  (`0x25640`) sets ALPHABLENDENABLE 1, BLENDOP, SRCBLEND and DESTBLEND inside the recording for materials
  with flag bit 0 (`0x258BB`). The state before BeginPushBuffer already held those values, so the replay
  ("recorded where it changed, live elsewhere") took the live state, and that is whatever the game set
  before each RunPushBuffer: 0 when the detail chunks had just been drawn, which depends on what is in
  view. The overlay then drew opaque: the dirt square. Now `recordDraw` scans the guest pushbuffer since the
  last draw for simple render state methods (`d3d.statesSet`, NV2A method per D3DRS 57-81) and a state
  the recording set wins even when it equals the old value. Checked by camera turns on the path (draw logs:
  the overlays blended in every frame, were opaque in the bad ones before) and in m007.
- The Green Cave (m009, "stage 10" to players; the hub's stage menu names it) missing its ceiling, a white sky
  showing through, and walls reduced to brown slabs (issue #14): the same replay leak, through CULLMODE. The
  recorder calls `SetRenderState_CullMode` inside the recording (`0x25AD1`; NONE for the cave's
  inward-facing chunks), the value it had at BeginPushBuffer, so the replay used the live cull mode (CCW, left
  by the draw before) and dropped the ceiling and the inner faces of the walls. Found by replaying with all
  recorded render states (fixed it), then by group and by index; none of the textures were wrong (dumped:
  t0 mossy rock, t1 green rock, t2 a 32x32 black additive layer). `d3d.statesSet` now also knows the complex
  states that write a method of their own, read from each setter in the title: CULLMODE 0x308 (always) and
  0x39C, FRONTFACE 0x3A0, ZENABLE 0x30C, STENCILENABLE 0x32C, STENCILFAIL 0x370, FOGCOLOR 0x2A8, VERTEXBLEND
  0x328, FILLMODE 0x38C, BACKFILLMODE 0x390, NORMALIZENORMALS 0x3A4 (the mask is a u128 over D3DRS 57-149).
  Left live on purpose, as the Xbox does: ZWRITEENABLE and FOGENABLE, which the replay caller `0x254E0` sets
  per object before each RunPushBuffer and the recorder does not touch (forcing the recorded Z write off
  showed the pillar hall through the cave wall). Still not covered: deferred states (fog enable, texture
  stages) and ZBIAS/TEXTUREFACTOR set to the value they had. Checked in m009 (D3D11 and Vulkan), m000,
  m001, m007.
- Crimson King's mane (issue #14, m004 Palace of Gold, first seen in the opening cutscene's "...in stone..." shot):
  the mane is not part of his model (`chr\c020.dat`: body, a red tuft, a club, all program 2A115F15) but Otogi's
  strand hair: vertex program D730B1B8 (guest 1E0A1F1), one FLOAT2 input, strands built from constants, texture
  `media\Hair2.dds` (red; the player's hair is `Hair.dds`, black), 90 draws, fog on. Its pixel shader is just the
  texture with the vertex alpha, and the program never writes oFog. The host started oFog at 0, which with
  FOGTABLEMODE NONE is fully fogged: the mane came out the fog colour (m004: FF081018, dark navy; black elsewhere).
  An unwritten oFog now starts at 1 (no fog), as the Xbox's red mane shows. 9 of the 235 programs never write oFog;
  stages 1 and 5 look the same otherwise (the player's black hair is the same program). Checked on d3d11, gl and
  vulkan. Not a recorded-pushbuffer or leaked-state problem (cf. stages 2 and 10).

## Draw cost (issue #2)
- Report: a 15 W laptop (i5-1035G1) at 15 fps on stage 2 (m001), 3,080 draws and 62-69 ms of guest work a frame.
  CPU-bound on the guest thread; resolution and backend make no difference.
- Bench: load a save, cheat `warp 1`, let m001's opening play; `RECOMP_FPS=1` prints guest ms and draws every 5 s.
  Development PC, d3d11, scale 1, at the 2,660-draw part of the opening, guest ms a frame after each step:
  - 28-31 as it was.
  - 26.5: `sub_000FA0C0`, the D3D pushbuffer kick, waited on a PFB flush bit the nv2a-ack thread clears once a
    millisecond; the ring fills several times a frame. Hooked in `manual.zig` to write PUT and return.
  - 24.2: sampler parameters written only when changed, stages with no texture skipped (`applyStages`). ANGLE
    rebuilds a sampler state on every write, changed or not.
  - 18.4: mesh cache (`gl_hle.zig`). Only about 100 of the draws are recorded pushbuffers, so caching those alone
    would have done nothing; nearly all the others repeat unchanged vertices too (skinning is in the vertex programs).
  - 16.1: lifted code at `-O2` (was `-O1`).
  - 16.0: `progGet` tries the last program first.
  - 13.3 (from 15.2 the day it was measured): DirectSound's APU register accesses call the register model
    instead of faulting into it. About 200 faults a frame, 6 of every 7 from one voice-volume routine. The
    lifter emits `xbox_apu_rd32`/`xbox_apu_wr32` for a dword at a fixed address in 0xFE800000-0xFE87FFFF (288
    sites); two byte accesses and anything computed still trap. `RECOMP_APU_TRACE` only sees the trapped ones.
- All 29 stages, old against new, busiest 5 s of the first 45 s after a warp: 33% to 61% less guest ms on every
  stage, about half on most. The heaviest (m003, m005, m014, m016, m017, m019, m021) were 29-36 ms and are 13-20.
  Nothing here is per stage, so there is no switch.
- Measured and left out: skipping unchanged uniform uploads (0.3 ms at best), a no-error EGL context (0.1 ms, and
  it makes a bad guest state value undefined behaviour).
- What is left: about 5 in ANGLE's draw call itself (2 us a draw), 3 in the rest of `draw`, the rest guest
  code. Fewer draws would need batching.
- Render thread: the game thread calls no GL. `draw`, Clear and whole-surface CopyRects are recorded into a
  frame (what interpolation recorded already, plus the bytes of textures whose hash changed and new render
  targets); Swap hands it over and waits until the render thread has shown the frame before, which is the 30 Hz
  pacing. The render thread draws the in-between passes and the frame itself in its slot. Three frames go round:
  one being built, the one being drawn and the one before it to blend from.
  - Shaders are kept by content, handle -> table index looked up when the draw is recorded, so a handle reused
    for another shader (heap reclaim) does not change draws already recorded. Tables are fixed-size (1024) so the
    render thread can read them while the game thread appends.
  - Read-backs: a CopyRects into part of a surface, or the game locking (`Lock2DSurface`, hooked) a surface a
    whole-surface copy left on the GPU, waits while the render thread draws what the game's frame has recorded
    so far on top of the frame before, and reads the pixels (`serveSync`). The post effects' two full-screen
    copies a frame did this at first: 18 of the game thread's 23 ms. They are GPU blits now (and filtered, at
    the render scale, where the read-back sampled nearest down to 640x480).
  - m001's opening at 2,300-2,500 draws, 120 Hz, scale 2: game thread 3.5 ms a frame (1.4 recording), render
    thread 17-18 ms over the four passes, 119.8-120 shown (single thread: 110-113).
  - Costs: one more game frame of latency (the hand-over). The debug menu and cheats run on the render thread
    and write guest memory from there.
  - Not tested: the game-over still (the Lock path); the pause menu, which blurs through render targets, is.

## Shader cache and the shader list
- A GL program is built the first time a draw needs it (`progGet`). Measured on the dev PC (RX 6700 XT, D3D11):
  5-10 ms each, all of it in `glLinkProgram`; the first draw after costs 0.5 ms, so ANGLE does not put the
  compile off to the draw and nothing has to be drawn to finish it.
- Disk cache: `blobInit` hands ANGLE `EGL_ANDROID_blob_cache` callbacks. Every blob is one file in
  `shader_cache\` beside `otogi.exe`, named by ANGLE's key in hex. A cached program links in about 1 ms.
  The key covers driver and backend, so after an update the old files are simply never asked for; deleting
  the folder is always safe. D3D11 stores one blob a program; Vulkan stores more (its pipeline cache too).
  Both tested. `RECOMP_SHADER_CACHE=0` turns it off.
- Otogi makes all its shaders at start-up: 46 vertex programs and 24 pixel shaders before the title, from
  fixed addresses in its image (0x1C01C0 to 0x1D48A0). So a program can be named across runs without holding
  any game data.
- The list, `src/shaders.bin` (embedded): 100-byte records (`Rec`), each a `Key` whose shader indexes are
  swapped for the guest address and hash of each shader. `warm()` runs at the end of `glInit`, while the game
  thread still waits: it registers each record's shaders from guest memory as the game would, checks the hash
  (another disc revision is skipped, and its programs are built on first use as before) and builds the
  program. It draws a bar only when the wait passes 50 ms. The log says how many came from disk.
- Recording: run from the repo root with `RECOMP_SHADER_RECORD=1`. `warm()` then reads the list from
  `src/shaders.bin` on disk and every program the game needs that it lacks is appended. Play the stages,
  rebuild, commit the file. Changing `Key` invalidates it (a comptime size check catches a size change):
  empty the file and record again.
- A vertex program's microcode is translated the first time it is needed (`vsGlsl`), and `genVs` needs
  the result. `warm()` must call it too: without it every listed program with a vertex shader was built
  empty and the whole 3D world was missing (HUD and text still drew), with no error in the log.
- Log lines, all `[SHADER]`: cache on / off / not available, a cache folder that cannot be written (once),
  a list entry skipped with the hash found and the hash listed, one line for each program built (start-up
  or "while playing, not on the list", its time, compiled or from disk; a failed one says what it draws is
  missing) and the start-up total. A report with stutter should show "while playing" lines: those are the
  programs to record.
- State on 2026-11-22: the list holds 284 programs, recorded by warping to every stage (m000 to m027 and
  m185, a minute each, with the pad script and the `warp` cheat) on a new game. m101 and m102 cannot be
  reached by warp and are not covered, nor are cutscenes, the shop or late-game weapons and spells; what
  they need is built on first use and cached. Dev PC, empty cache: 2.0 s on D3D11, 3.0 s on GL, 0.4 s on
  Vulkan; cached: 0.4 to 0.8 s, 0.5 s, 0.1 s. D3D11 start-up time with a full cache varies run to run.

## Menus in game (RmlUi)
- Every menu in the game is RmlUi 6.3, the launcher's UI library (Dear ImGui is gone from the project). `build.zig`
  `addRmlUi` compiles RmlUi's core, FreeType and the given backends plus a host file; the game's copy is a static
  library `ui` (so its flags stay off the lifted C) with RmlUi's `RmlUi_Platform_SDL` (SDL3,
  `RMLUI_SDL_VERSION_MAJOR=3`) and `RmlUi_Renderer_GL3`. That renderer picks GL ES 3 (`#version 300 es` shaders,
  `GLES3/gl3.h`, no glad loader, no `GL_CLAMP_TO_BORDER`/`GL_FRAMEBUFFER_SRGB`) only for Emscripten or Android, so
  `-DRMLUI_PLATFORM_EMSCRIPTEN` is passed to the backend files alone; RmlUi's core reads that macro only in
  `LogDefault.cpp`. `NDEBUG` is defined, or the renderer calls `glGetError` after each step.
- `src/ui.cpp` hosts it (`setup/ui_common.h` is what it shares with the launcher's `setup/window.cpp`: the file
  interface and `ui_set`/`ui_attr`/`ui_class`/`ui_value`); `src/ui.zig` is its Zig side: the embedded files
  (`setup/ui/theme.rcss` and the Shippori font through anonymous imports, `src/ui/settings.rml`, `src/ui/debug.rml`),
  the command queue for on* attributes, start-up. Fonts: Segoe UI and Consolas from `%WINDIR%\Fonts`, as the
  launcher. RmlUi starts the first time a menu or the overlay is wanted; until then `debug_menu.draw` returns after
  a few compares.
- Two contexts: 0 the pause menu and metrics overlay (dp = window height / 600: 15 dp text is 27 px at 1080p,
  36 at 1440p, 54 at 4K), 1 the debug menu (dp 1.25, growing past 1080p). Drawn at the end of `blitWindow`, on the
  render thread, into frame buffer 0 after the game frame (and its in-between blend), so shots include them and
  every shown frame has them, held ones too. `ui_frame` saves and restores the GL state the game expects (program,
  VAO, array buffer, texture and sampler on unit 0, active unit, unpack alignment) and binds sampler 0 to none:
  the game's samplers would otherwise filter the UI's textures. RmlUi's GL3 renderer draws into its own MSAA layer
  and blends it over the window; with only the overlay shown, context 0 is sized to the overlay's corner box
  (`ui.frame`), so that layer stays small. Cost on the dev PC (RX 6700 XT, 1440p): 0.06 ms CPU a frame for the
  overlay alone, 0.1 ms with the page open.
- Input (`debug_menu.event`): F1 and F10 toggle. The pause menu takes every SDL event while open (key presses do
  not reach the game). The debug menu takes the mouse, and keys only while one of its text fields has the focus
  (`ui_typing`), so the game plays with it open and Enter does not click the last button. Pads: `input.poll`
  turns the merged host pads' d-pad/left stick, A, B, LB and RB into `ui_pad` while the menu is open (moves repeat; the
  first focuses the first control; A clicks; B, LB and RB go back to Zig). A move with nothing focused focuses the first control
  (keyboard too). Navigation is RmlUi's spatial `nav: auto` from the theme; on the page every control sits under
  its label at the left, so up/down go row by row (beside the label, the right-hand toggles were skipped).
- Text fields in the pause menu's settings apply on Enter (`linebreak` in RmlUi's change event; `ui.cpp`'s listener drops
  the others), so a half-typed resolution never switches the screen mode. The debug menu's apply as you type.
- `ui_set` skips markup equal to the last set on the same element; it keys on the element too, since markup set on
  a parent makes new, empty children (seen: the steppers' values vanished after the form was rebuilt).
- Testing by script, the window in the background: `PostMessage` WM_KEYDOWN/UP with the scan code in lParam (bits
  16-23; arrows extended) reaches SDL and the menus; without a scan code SDL sees no arrow keys. Mouse: post
  WM_MOUSEMOVE, WM_LBUTTONDOWN and WM_LBUTTONUP back to back (SDL's mouse-leave for a pointer outside the window
  must come after them); a click right after a screenshot was sometimes lost. Typed characters (WM_CHAR from posted
  key downs) arrived only in some runs: text input needs keyboard focus. Screenshots: `logs\drawlog`, or
  `PrintWindow` with `PW_CLIENTONLY | PW_RENDERFULLCONTENT` (3) on the window, which also works in the background.
  Steam Deck size: `SetWindowPos` the window (`window = 0`) to a 1280x800 client area.

## Debug menu (F1)
- `src/debug_menu.zig` and `src/cheats.zig`, document `src/ui/debug.rml` (the launcher's theme, smaller): a window
  over the game, dragged by its title bar (`<handle move_target="#document">`). `RECOMP_DEBUG_MENU=1` opens it at
  boot. Its position is not kept (ImGui kept it in `debug_menu.ini`; that file is no longer read).
- Render tab: renderer, settings, game/shown fps, guest work time per frame (from the end of one Swap to the start of the
  next) and the part in draw() as bar graphs (120 frames, 0 to 50 ms; `ui_bars` draws them into a 120x64 texture each,
  shown through `decorator: image(graph:<id>)`, which ui.cpp's `Renderer::LoadTexture` serves) and a count
  of frames over 33.3 ms, CPU and RAM, "Profile 3 s" (`logs\sample`), last frame's draws/clears/CopyRects/texture
  uploads (`gl_hle.last`), frustum tests by call site (fold-out), host cache sizes, pause and frame step (Swap shows
  the held frame until resumed), and the metrics overlay level (saved to settings.ini as the page does).
- Cost (issue #41, "F1 drops frames"): the graphs were 240 `div`s whose heights changed every game frame. RmlUi
  re-laid them out and re-meshed them (about 250 meshes a shown frame), and each mesh is a new VAO and two new
  buffers; ANGLE's D3D11 backend charges about 15 us to make one and 17 us to draw it the first time. The open
  menu cost 10.3 ms of the render thread a shown frame on D3D11 (1.3 on gl), and m000 showed 60 frames a
  second instead of 143 (dev PC, 1440p, 144 Hz). As textures: 0.9 ms, 140 shown. Measured by timing
  `debug_menu.draw` and a counting subclass of the GL3 renderer.
- Memory tab: hex view and u32 write at a guest VA (address and value in hex).
- Cheats tab (`src/cheats.zig`; addresses from the lifted code, all static): story stage `0x13DAC08`, all-stages flag
  `0x13DAC04`, stage order `0x1B98A0`, stage records `0x1D2C88` (0x3C each, +0x18 bit 0 cleared), exit request
  `0x1D80EC` (-1 none, 1 hub), status `0x13DA270` (level, +0x18 exp, +0x1C money, +0x24 max life), player object
  `0x13C91D0` (HP f32 `0x13D8BA8`, shown HP `+4`, max i32 `+8`; magic f32 `0x13D8BB4`, max `+4`), inventories
  (16-byte entries, +8 owned/quantity): weapons `0x13DA4C8` count `0x13DAAD0`, magic `0x13DA170`/`0x13DA8C8`,
  accessories `0x13DA2C0`/`0x13DA4C0`, items `0x13DA8D0`/`0x13DA8CC`. Stages are chips (the 29 of the stage order),
  draw and fog distance are steppers over `logic.distances` (ImGui had sliders, 0.25 to 8).
- Warp sets the story stage and requests exit 1; the hub then opens on that stage. Tested: stage 1 to m005 (the
  hub's Next Stage loaded `map\m005`), and again on RmlUi from m007 (GL backend). Give-all, max money, god mode and
  infinite magic tested in stage 1.
- Seen with it: in m005 the magic gauge draws on a white square (not looked into).

## Pause menu (F10; was the settings page, issue #10)
- `src/settings_menu.zig`, document `src/ui/settings.rml`. F10 or Back+Start on any pad toggles it. A panel down the
  left over the held, dimmed game frame (a gradient, so the game stays in view on the right), sized for a pad and a
  1280x800 handheld: dp = window height / 600 is 1.33 px there, rows are 52 dp. Three views:
  - Main: Resume, Settings, then at the bottom Quit to launcher and Quit to desktop (`.item`, `nav: vertical`).
  - Settings: the panel widens to 860 dp; tabs Display, Graphics, Controls, Other (`logic.Known.tab`, `logic.tabOf`;
    keys the table lacks go under Other), one tab's rows at a time. The tabs are not focusable: LB/RB, Q/E or a
    tap switch them, so up/down stay on the rows. Each row's help (its `;` lines in settings.ini) is hidden; a
    focus listener in `ui.cpp` (`FocusHelp`, capture phase on the document) copies the focused row's into `#desc`.
  - Confirm: "Quit to the desktop?" / launcher, with "No, keep playing" focused.
  B / Esc go back one view (from Main: resume). Each view change focuses a row by id (`ui_focus`, with the focus
  ring); Settings focuses its first control (`ui_focus_first`; hidden views and the tabs are skipped). The hints
  along the bottom are the pad's (A, B, LB RB) while a host pad is connected (`input.connected`), else the keys.
- Quit to desktop is `std.process.exit(0)`, as closing the window. Quit to launcher starts the launcher beside the
  game (the working directory; the launcher's `installSelf` puts `otogi-xunchain.exe` /
  `otogi-xunchain-linux-x86_64` there) with `host.startClean`, which drops every `RECOMP_*` variable: settings.ini
  put them in the game's environment, and the launcher would pass them to the next game, where they win over the
  file. On Linux it is `fork`, `setsid` and `execve` with stdin/out/err on /dev/null (posix_spawn would hand it the
  game's otogi.log as its output). The button is hidden when the file is missing (a dev build). The launcher is single-instance
  (`win_other_instance`): on Windows a named mutex, and a second one brings the first's window (class
  `OtogiLauncher`) forward and quits; on Linux an `flock` on `$XDG_RUNTIME_DIR/otogi-xunchain.lock` (close on exec,
  or the game would inherit it), and the second just quits (Wayland lets no app raise another's window). A start
  with arguments (an update's `--rebuild`, which overlaps the old launcher) always runs. Tested on Windows and in
  WSL: started from the game when none was open, and only the open one left when one was. Without `setsid` the
  launcher died with the game's session (seen in WSL when its `wsl.exe` ended).
- Settings rows: the launcher's look (`setup/ui/theme.rcss`) and its rows: `logic.formRml` writes the form's markup (chips, toggles,
  steppers, text fields, the resolution chips with Custom), `logic.formValues` sets the values by id (so a change
  keeps the focus) and `logic.formCommand` turns a click into the key and value to save; the launcher's Settings
  page uses the same three. While the menu is open `debug_menu.holdFrame` holds the game (the debug menu's pause
  path), key presses go only to the menu and the guest pad reads neutral. Back+Start is detected in `input.poll` on
  the merged host pads; from the moment both are down until both are up the guest sees neither, so the combo does
  not also reach the game. Back does nothing visible in a stage (tested with `RECOMP_PAD_SCRIPT` in m000); Start is
  the game's own pause menu, so pressing Start well before Back can still open it under ours.
- Rows come from `settings.ini` through `setup/logic.zig` (`entries`, `withValue`, the `known` table with labels
  and choices, shared with the launcher; the game imports it as module `logic`). A key the table lacks shows
  as a toggle if its value is 0 or 1, else as a text field (`logic.kindOf`; the launcher too now), so new keys appear
  without code. A change rewrites only its line, `_putenv`s `RECOMP_<KEY>` and, for `known` entries marked `.live`,
  re-applies on the render thread: framerate (`frRate`), vsync (`applyVsync`), window/resolution (`applyWindow`, the
  Alt+Enter path), draw/fog distance (`cheats.scales_read`), metrics, texture_filter (`gl_hle.tex_filter`); cam_invert and show_mouse are read from the
  environment as used. The rest say "applies after restart". The menu shows the file's values: an environment
  variable that wins over the file is not shown.
- Scripted: `set <key> <value>` in `logs\cheat` saves and applies as the menu does.

## Metrics overlay
- `metrics` in settings.ini: 0 off, 1 shown frames per second, 2 also the average and worst time between shown frames,
  the game's own steps a second, its work per step (guest ms, as `RECOMP_FPS` logs it) and draws per step, the
  backend, the window size and the internal scale. `metrics_corner`: 0 top right, 1 top left, 2 bottom right, 3
  bottom left. Both live, from the settings page, the F1 Render tab or `logs\cheat`.
- See-through text with an outline (RmlUi `font-effect: outline`), no panel, in context 0 (`#metrics`), scaled with
  the window height. It takes no input and never holds the game. Its numbers come from `debug_menu.sampleRates`
  over half a second, so its markup changes twice a second (`ui_set` skips the same text). It replaces PR #30's
  `fps_counter` (never released).
- With the F1 menu open at the top left, the overlay in that corner draws over it.

## Setup (M6)
- `zig build setup` makes `zig-out\bin\otogi-xunchain-setup.exe` (~4 MB, ReleaseSmall). It embeds `git archive HEAD` as a
  zip, so commit first. GUI: Win32 + D3D11 (`setup/window.cpp`, after ImGui's example), UI and pipeline in
  `setup/main.zig`. `otogi-xunchain-setup.exe <iso> <out>` starts at once (for tests).
- Steps, stamped in `<out>\build\.stamps` (a step that runs reruns every later one): check `default.xbe` in the
  ISO (`src/xiso.zig`), extract to `<out>\game`, unpack the source to `<out>\build`, download Zig 0.17.0, Python
  3.14.7 embeddable and the Capstone 5.0.9 wheel (SHA-256 pinned in `setup/main.zig`, kept in
  `<out>\build\downloads`), lift (xbe_parser, disasm, func_id, abi_analysis, recomp), `zig build --prefix <out>
  --prefix-exe-dir .` (`-j1` under 16 GB of RAM), copy `settings.ini` unless the player has one.
- Embeddable Python takes its sys.path from `python314._pth`; setup writes the site-packages and toolkit paths there.
- Tool output: stdout and stderr are `.pipe`s, drained by two threads into `<out>\setup.log`. Passing the log as
  `.file` does not work: Zig 0.17's Windows spawn reopens a `.file` handle by name, so the tool writes from offset 0 over
  the log (and an anonymous pipe fails to reopen with `NoDevice`).
- Zig's cache goes to `<out>\build\zig-cache` through `ZIG_GLOBAL_CACHE_DIR`; 0.17's `zig build` has no
  `--global-cache-dir`.
- The log starts with support info: setup commit, Windows build, CPU, RAM, GPU (DXGI adapter), ISO path and size,
  install folder and free space; each step line carries its start time. The UI has Copy log (whole file to the
  clipboard) and Open log file.
- Look: the game's own menu art, bundled (`setup/assets/art/`, ripped from the disc to JPEG/PNG, loaded through WIC):
  the `title.dds` logo on brocade fading to `fe_end00` Raikoh in the header, `fe_bg03A` red waves as the backdrop (dropped by the launcher),
  the `fe_lo000` red brush stroke under the Build button and the running step. Dark panels with gold edges, light
  text, steps left and log right. Shippori Mincho B1 Bold (OFL, subset to 130 KB with fontTools); Segoe UI and
  Consolas come from Windows. Bundling the art is an owner's-choice exception to the no-game-data rule.
- Time estimate: per-step seconds from a measured first run (`step_secs` in `setup/main.zig`): extract 5 s (warm
  cache; 20 assumed), source 1 s, Zig 19 s, Python 1 s, lift 231 s (disasm 189 s), compile 238 s; 8 min 15 s in all.
  Steps already stamped count 0; the compile counts 2.5x under 16 GB of RAM. Before a run setup shows the total for
  what is left; during it, time left and elapsed.
- Stop: the main button turns into "Stop the build" (click twice). Tools run in a job object (KILL_ON_JOB_CLOSE);
  Stop terminates the job, so zig's compiler children die too, and closing setup mid-build does the same. Extract and
  downloads run in-process and finish their step first. Tested: stop during the compile left no processes.
- The last disc image that checked out is remembered in `otogi-setup-iso.txt` beside the exe; without one, setup
  tries the first `.iso` beside the exe.
- Dumps (issue #11, discussion #3; `checkXbe` in `setup/logic.zig`). Sources: a redump ISO (XDVDFS at 0x18300000),
  an XISO (at 0; `Image.open` already tried that base), or a folder of the disc's files (picked as the folder or its
  `default.xbe`; copied with `copyTree`). `default.xbe` is then one of: the redump's (SHA-1 `abf12bb6...`); the
  same with extract-xiso's media patch, which XISOs and repacked HDD rips carry: `E8 CA FD FF FF 85 C0 7D`
  (`call; test eax,eax; jge`) at file offset 0xD5955 becomes `... EB` (`jmp`), the only byte that differs in the
  owner's XISO (SHA-1 `25f42754...`); setup undoes it in memory, the hash then matches, and the restored file
  goes into `game\` so the lift is the verified one; any other bytes with the certificate's title ID 0x46530002
  and a game region with North America (bit 0): a warning, the build goes on (a player's mismatched dump built and
  played); anything else (another game, region 2 = Japan) is refused.
- Downloads (issue #1, "stops when IMG-GUI cannot be fetched"): already front-loaded. Step 3 runs `zig build
  --fetch` (ANGLE, SDL3, RmlUi and FreeType: the game's menus are RmlUi too),
  step 4 Python and Capstone, all before the lift; each is tried 3 times, finished downloads are kept by hash and
  steps by stamp, so Try again resumes.
- Run on this machine (2026-11-01): full pipeline ~7 min (compile alone ~2.5 min with an empty cache); the lifted C matched `src/recomp/gen` exactly; the built
  `<out>\otogi.exe` boots to the title. Not yet run on a clean VM (the M6 exit check).

## Launcher (RmlUi, 2026-11-22)
- Setup became the launcher, `otogi-xunchain.exe`: the same build pipeline (above) plus Play, Settings, Saves and
  What's new pages and self-update. The UI moved from Dear ImGui to RmlUi 6.3 (MIT) with FreeType 2.14.3 for fonts.
  The game's menus followed (see "Menus in game").
- Build: `launcherModule` in `build.zig` compiles RmlUi's `Source/Core` (walked at configure time), its
  `RmlUi_Platform_Win32` and `RmlUi_Renderer_DX11` backends as they ship, and FreeType's default module set, all by
  `zig c++`/`zig cc`, no CMake (`addRmlUi`, shared with the game's menus). The launcher step is skipped where
  `commit.txt` exists (the player's copy of the source). RmlUi and FreeType were lazy packages while only the
  launcher used them; the game needs them now, so every build fetches them. ~9.1 MB exe (ReleaseSmall, with
  `source.zip`).
- Host (`setup/window.cpp`): Win32 + D3D11 as before, frameless (`WM_NCCALCSIZE` returns 0, DWM frame margin of 1
  keeps the shadow and rounded corners). `WM_NCHITTEST` makes `#titlebar` drag the window unless the point is over
  something with `onclick`. Files: `ui_file` (Zig) serves `setup/ui/*` and `setup/assets/*` from the exe, else the
  disk (Windows fonts). Images go through WIC, premultiplied (`GUID_WICPixelFormat32bppPRGBA`).
- Zig drives the page by id: `ui_set` (inner markup, skipped when unchanged, so `draw()` sets everything every
  frame), `ui_attr`, `ui_class`, `ui_value` (not while focused). Every `on*` attribute is a command:
  `onclick="page" value="saves"` reaches `ui_event("page", "saves")`, queued and handled after the frame, because a
  handler may replace the element RmlUi is still dispatching on. The settings form is built once from
  `settings.ini` and values are applied by id, so a click keeps the controller's focus.
- RCSS learned the hard way: no default styles at all (div/p need `display: block`); text inside a flex row needs a
  wrapper element; `animation-delay`/`-duration` are not properties, only the `animation` shorthand (`9s 2.5s
  linear-in-out infinite rise`); box-shadow cannot transition; a JPEG drawn on black is opaque, so the logo band
  fades out over Raikoh with `mask-image` rather than a black overlay on top. `OTOGI_UI_LOG=<file>` writes RmlUi's
  warnings (bad markup, unknown properties) there.
- Controller: XInput pad 0 polled each frame; d-pad/stick move focus (`nav: auto`, first press tabs to the first
  control; arrow keys too), A clicks the focused element, B is "back", LB/RB switch pages. Enter/Space click a
  focused button, Esc is "back" (out of a text field first).
- Pad-first layout (2026-12-21, after the pause menu): the sidebar is the pause menu's list of big rows (`.item`,
  `nav: vertical`, now in `theme.rcss` with `#tabs` and `#hints`) with Quit at the bottom. Two levels: A on a row opens
  the page and focuses its first control (`ui_focus_in` in `ui_common.h`, not a text field: that would start
  typing); B goes from a page back to its row, and from the list asks to quit (`#confirm`, "No" focused, `nav-up`/
  `nav-down` kept inside it). A mouse click focuses without `:focus-visible` (RmlUi's `Context` mouse path), so
  `ui_focus_in` moves the focus only when the focus was the pad's or the keyboard's, and a click on a row leaves it.
  LB/RB inside Settings step its tabs (`logic.cycle`, `logic.tabOf`, as the pause menu), else the pages. Commands are
  handled before `draw()` shows the page, so focus moves wait for the end of `draw()` (`Ui.focus`). The hint bar
  shows while `win_pad()` (Windows: XInput pad 0; Linux: an SDL gamepad); the first pad seen focuses the page.
  Quit during a build calls `stopBuild` first: on Linux the tools would outlive the launcher.
- Look: gold (#d4a84b, #f2cd6e) on warm ink, crimson only for PLAY, which "breathes" (a background-color
  animation) while focused. Pages fade and rise in (`animation` on `.page.shown`, so it restarts each time a page
  is shown); toasts and the version list slide; the tile lifts with a `transform` transition.
- Install has three tabs, like Settings (mouse, or LB/RB inside the page): Status, Build, Log (`Ui.inst_tab`; class
  t-status / t-build / t-log on `#page-install`). Status shows the build's state (`Ui.installState`: building, done,
  failed; class too) and is hidden before any build (setup). When the state changes the tab follows (a build
  starting or failing shows Status; nothing built shows Build) and the focus goes into the new tab; otherwise the
  player moves freely, so a stray "Build again..." is one tab away from undone. A failure also shows the log under
  Status. Building is never stopped by Build: Stop is its own command ("stop"), pressed twice. Done says "go to
  Play" and hides Open folder, Build again and Uninstall behind "Manage the install" (`Ui.manage`). Uninstall
  (`removeGame`, on its own thread) deletes only build.zig's installed files, `game\` and `build\`; the launcher,
  settings.ini, logs and saves stay, and settings.ini keeps the launcher's folder the install folder. The path
  fields show only on "Type the paths instead".
- Icons on Linux: `logic.icon_map` swaps each MDL2 code point for a Unicode symbol, at compile time in
  `launcher.rml` and at run time (`setRml`, which all of main.zig's markup goes through) in markup built in Zig.
  Before, only `launcher.rml` was swapped, so the version button's arrow and the Saves rows' icons were boxes on
  Linux. A test in `logic.zig` fails for an icon in `launcher.rml` or `main.zig` without a line in the map, or
  whose symbol is not in `icon_charset` (what fontconfig is asked to cover). The `ux-review` skill
  (`.claude/skills/ux-review`) screenshots every page and state on both systems for what a test cannot see.
- SteamOS Game Mode (`SteamGamepadUI=1` or `XDG_CURRENT_DESKTOP=gamescope`; `OTOGI_CONSOLE=1` forces it, Windows
  too for a look): the body gets class `console` (no title bar), the SDL window goes fullscreen and dp = height /
  800, so a Deck is 1 dp a pixel and a 4K TV is 2.7. A on a text field opens `steam://open/keyboard` (untested: the
  VM has no Game Mode).
- Settings: `setup/logic.zig` reads `settings.ini` into entries (key, value, the `;` lines above it as help) and
  rewrites one line on a change (`withValue`), keeping everything else. Known keys get chips, toggles or a stepper.
  The fullscreen resolution lists the primary display's modes (`EnumDisplaySettingsW`, 1280x720 and up, largest
  first, at most 10: the display the game changes), Desktop's (empty), and Custom, which shows a text field.
- Saves: `%LOCALAPPDATA%\Otogi\UDATA\46530002\<id>\`, one folder per save; `SaveMeta.xbx` is UTF-16 with
  `Name=OTOGI01 LV02 00:02`; `game.xsv` marks a game save, `map.xsv` a stage's data. Back up copies `UDATA`.
- Updates: a thread reads `api.github.com/repos/Guuzzeji/otogi-xunchain/releases` (`OTOGI_RELEASES_URL` overrides,
  for tests). A release newer than `build_info.version` with an asset named `otogi-xunchain.exe` shows Update. It
  downloads to `<exe>.new`, renames the running exe to `.old` (Windows allows renaming, not overwriting, a running
  exe), moves the new one in, and starts it with `--rebuild <out>`: every stamp but `extract` is deleted and the build
  runs. The disc check is skipped once `extract` is stamped, so no ISO is needed. `.old` is deleted on the next start.
- The version list beside Play offers every release with that asset (older ones shipped only setup, so they are left
  out) and switches the same way, downgrades too: the older launcher rebuilds its own source. Its XInput is read only
  while the launcher is the foreground window, or A in the game would click the launcher's focused button.
- Help & logs: a viewer for `<out>\otogi.log` (the game opens it with FILE_SHARE_READ, so it can be read while the
  game runs) and `<out>\setup.log`: the last 96 KB, re-read each second while the page is open, 400 lines shown.
  Report opens `issues/new?labels=bug&body=...` (version and `machine()`: Windows, CPU, RAM, GPU) and copies the whole
  log to the clipboard, since a URL cannot carry a file. Questions go to Discussions. `onclick="url"` opens only
  `https://github.com/` links.
- Icons: `setup/assets/make-icons.ps1` draws both `.ico` files; `setup/launcher.rc` and `src/otogi.rc` embed them as
  icon 1 (`addWin32ResourceFile`, Zig's own resource compiler). The launcher's window class loads icon 1 (`window.cpp`);
  SDL3 gives the game's window the exe's first icon by itself.
- Zig caches the configure step: after `src/recomp/gen` appears, a `zig build` that configured without it still
  links none of it (undefined `recomp_lookup`...). Changing an option (`-Doptimize=ReleaseFast`) reconfigures.
- After a build the launcher copies itself to `<out>\otogi-xunchain.exe`. Started from a folder that has `otogi.exe`,
  `game\default.xbe` or `build\.stamps`, it takes that folder as the install folder; anywhere else, `<exe dir>\Otogi`.
- Testing by script without stealing focus: `PrintWindow(hwnd, dc, PW_CLIENTONLY | PW_RENDERFULLCONTENT)` captures
  the window even when covered; clicks are posted `WM_MOUSEMOVE` + `WM_LBUTTONDOWN` + `WM_LBUTTONUP` in one go (with a
  pause between, RmlUi's `TrackMouseEvent` sees the real cursor outside and drops the hover).

## Versions and releases
- The version is `build.zig.zon`'s `.version` (semver; 0.6.0 = M6). `build.zig` passes it and the short commit to both
  exes as module `build_info`: the game log's first line, the debug menu, setup's window title and `setup.log`.
- `CHANGELOG.md` (Keep a Changelog): add entries under `## [Unreleased]` as work lands.
- GitHub Actions (github.com/Guuzzeji/otogi-xunchain):
  - `ci.yml` on push to main and on pull requests: changelog has a section for the current version, `zig build setup`,
    `zig build test`, setup exe as an artifact. The game itself is not built (it needs the lifted C from a disc).
  - `pr.yml` on pull requests (and body edits): exactly one box ticked under "Release" in the PR body
    (`.github/pull_request_template.md`: major, minor, patch, none), and unless none, an entry under Unreleased.
  - `release.yml` only by hand (Actions > Release > Run workflow), so several merged PRs ship as one release. Bump
    "auto" (the default) reads the bodies of PRs merged into main since the last tag (`gh pr list --search merged:>`
    the tag commit's time) and takes the biggest ticked box, major > minor > patch; if every box was none it releases
    nothing. It then moves Unreleased into a dated section, commits "Release vX.Y.Z" to main, tags, builds setup,
    pushes, and publishes a release with `otogi-xunchain.exe` (`otogi-xunchain-setup.exe` up to v0.8.0), the font's
    OFL text, `THIRD-PARTY-NOTICES.txt` (RmlUi, FreeType), and that changelog section as notes. A chosen bump
    overrides auto; "none" releases the current version as it is. Runs are serialized (`concurrency: release`); if a
    merge lands during a build the push fails, and re-running the job bumps again.
    It used to run on every merged PR, which released #19 to #25 as six versions in one night.
  - The bump and changelog shell and the box parser were dry-run locally on scratch copies.

## Linux (M8, 2026-11-22)
- Build: `zig build` on a Linux host targets the host (Windows still defaults to x86_64-windows-gnu). Links the system's
  SDL3, EGL and GL ES; their headers come from the SDL mingw zip and ANGLE's zip, which hold the same headers
  for every OS (see "Headers" below). `toolkit_c` is split into the
  common set, `toolkit_windows` (D3D11, Media Foundation, GDI, raw input, XAudio2's twin) and `toolkit_posix`
  (`platform/win32_compat.c`). `src/linux_stubs.c` covers what the left-out files provide and Otogi never calls
  (the RECOMP_FB_WINDOW debug window, `mkb_merge`). ANGLE and the SDL mingw zip are lazy; Linux fetches them for the headers only.
- Host: `src/host.zig` holds the few OS calls std has no io-free form of (lock + condition, steady clock, sleep,
  mkdir, setenv, CPU and RAM for the debug menu); `gl_hle`, `input` and `debug_menu` use it in place of their own
  kernel32 externs. Paths use `/` (Windows takes it too). Saves: `$XDG_DATA_HOME/Otogi`, else `~/.local/share/Otogi`.
- Renderer: on Linux SDL makes the GL ES 3.0 context (`SDL_WINDOW_OPENGL`, `SDL_HINT_VIDEO_FORCE_EGL` so the shader
  cache can hook the EGL display); `angleContext` is Windows only. `eglSetBlobCacheFuncsANDROID` is looked up with
  `eglGetProcAddress` on both (Mesa does not export it). Mesa has `GL_EXT_depth_clamp` and S3TC.
- WSLg: Mesa falls back to llvmpipe (~21 ms a frame, still 30 game fps at 2x). `GALLIUM_DRIVER=d3d12
  MESA_D3D12_DEFAULT_ADAPTER_NAME=AMD` runs it on the GPU through WSL's D3D12 (0.3 ms). Real Linux picks the GPU.
- Trapped MMIO (RECOMP_AC97_READY): xboxrecomp only decoded faulting x86-64 instructions from a Win32 CONTEXT, so on
  x86-64 Linux the first DirectSound register access killed the game. `platform/mmio_decode.h` now takes an
  `mmio_ctx_t` (CONTEXT or `ucontext_t`, gregs indices hard-coded), and the APU hook, the AC'97 write trap
  (emulated, as on arm64; no trap-flag step) and `xbox_PosixMmioFault` cover x86-64 Linux. `src/main.zig` installs a
  SIGSEGV/SIGBUS handler that calls it, else prints the crash report (exe offset for `addr2line`).
- Handles: the bridge passes untagged guest values through as handles (KeSetEvent on a KEVENT it never registered).
  Win32 rejects them; `win32_compat.c` cast them to objects and crashed (SetEvent on host 0x106B6C). Objects now live
  in one reserved arena (`obj_of`): a handle is valid only as a live slot there, else ERROR_INVALID_HANDLE / WAIT_FAILED.
- File names: the disc keeps its case (`media/FONT14.xpr`), the title asks for `d:\media\font14.xpr`.
  `kernel_path.c`'s POSIX `xbox_translate_path` folds each missing component to the entry that matches ignoring case
  (`fold_case`); unmatched tails keep the title's spelling, for creates. The nine `d:\sfx\*.dds` misses happen on
  Windows too.
- Menus (RmlUi, src/ui.cpp): the same SDL3 + GL3 (GL ES mode) backends on Mesa; the `ui` library links SDL3 and
  GLESv2 on Linux only for their headers. Segoe UI and Consolas do not exist there and RmlUi does not fall back for
  a missing family (text is not drawn), so `ui.zig` loads fontconfig's `sans-serif`, `sans-serif:bold` and
  `monospace` (`fc-match`) under those names (`ui_font_as`, setup/ui_common.h). `settings_menu` sets the
  environment through `host.setEnv`, where an empty value removes it, as `_putenv` does.
- Guest memory: offset-based, so nothing needs the low 4 GB; `RECOMP_EXT_VMA=1` (set by main.zig on Linux) holds the
  whole 4 GB window, so device windows above guest RAM are not taken by the OS's own maps.
- Launcher (stage 2, 2026-11-23): `setup/window_sdl.cpp` is `window.cpp`'s twin (same C functions) on RmlUi's SDL3
  platform and GL3 renderer in GL ES mode, as the game's menus: borderless with `SDL_SetWindowHitTest` for the page's
  own title bar and edges, SDL gamepads for the pad controls, SDL's file dialogs (portal or zenity; the Browse
  buttons do nothing without one, the boxes take typed paths), `SDL_OpenURL` (xdg-open) for files and links,
  `SDL_GetFullscreenDisplayModes` for the resolution list. `setup/main.zig` writes paths with `\` and `os()` turns
  them to `/` at compile time. Per OS: the downloads (Zig's tar.xz, python-build-standalone 3.14.7 `install_only`
  tar.gz, Capstone's manylinux wheel into its `site-packages`; no `._pth`: `-m` from `xboxrecomp/` finds the
  toolkit), Stop (each tool in its own process group, `kill(-pgid)`, for Windows' job), free space (`statvfs` of the
  nearest existing folder), the system line (`/proc/sys/kernel/osrelease`, `/etc/os-release`, `/proc/cpuinfo`),
  Play (spawns `<out>/otogi` with the install folder as its working folder), self-update (asset
  `otogi-xunchain-linux-x86_64`, `\x7fELF` checked, made executable, `rename`). Step 1 fails at once if the SDL3, EGL
  or GL ES headers are missing, not after the lift. Not done: tools outlive a launcher closed mid-build (no
  PR_SET_PDEATHSIG); the game is not reaped (a zombie until the launcher exits).
- Launcher frame rate: capped at 60 (10 unfocused) by sleeping, as V-sync does not always hold. On llvmpipe (WSLg's
  default) a frame costs ~170 ms of CPU across ~3 cores (the hero's mask-image layer, 2x MSAA layers at 1280x860):
  18 fps, ~315% CPU, whatever the cap. On the GPU (`GALLIUM_DRIVER=d3d12`) 29% of one core. The first full build in
  WSL from an empty folder took 7 min 20 s (lift 4.6 min, compile 1.7 min with -j1), launcher running meanwhile.
- Launcher look on Linux: the art is PNG now on both (JPEG has no decoder on Linux without a library, and SDL only
  reads PNG from 3.4): `setup/png.zig` decodes 8-bit RGB/RGBA, tested against System.Drawing's pixels. Fonts as in
  the game (fontconfig under Segoe UI and Consolas); the Segoe MDL2 icons become Unicode symbols at compile time
  (`icons()`, `icon_map`), drawn by whatever font fontconfig finds with all of them (`:charset=`; DejaVu Sans).
- Release: Linux launchers are built in `debian:trixie` (the oldest common distro with SDL3, so its glibc 2.41 is the
  floor), in CI and in `release.yml`. The release's version commit and tag go to both build jobs as a git bundle and
  are pushed only once both launchers built and passed the tests.
- CPU target (issue #43, 2026-12-05): the 0.13.0 Linux launcher died of SIGILL on the Steam Deck (Zen 2) before any
  window, at `vmovups %zmm0` (AVX-512F) in `main`; the asset held 5894 zmm instructions. `build.zig` gave Linux the
  default target `.{}`, which is the building machine's CPU, so the release carried the GitHub runner's AVX-512.
  Windows never had this: naming `cpu_arch` makes Zig pick the baseline model. Linux is now
  `.{ .cpu_model = .baseline }` (still the host OS and ABI, so the system SDL3/EGL are found): plain x86-64, SSE2,
  for the launcher and the game the player builds alike, as on Windows; `-Dcpu=native` opts in. CI and the release
  run `.github/check-baseline.sh` on both launchers: every instruction `objdump` lists, not just ymm/zmm registers
  (the first check, which an `x86_64_v2` build with 1300-odd SSE4/POPCNT instructions passed). It fails on any VEX or
  EVEX instruction, AVX-512 mask register, SSE3/SSSE3/SSE4.x/SSE4a, POPCNT, LZCNT, TZCNT, MOVBE, CX16, BMI1/2, ADX,
  AES, SHA or RDRAND (2026-12-21: 0 in 600k Linux and 621k Windows instructions). Tests and the `xiso`/`pe` tools
  stay on `b.graph.host` (never shipped).
- Environment (issue #49, 2026-12-20): the 0.13.1 launcher segfaulted on the Steam Deck (desktop mode) right after
  logging `> zig build --fetch`. Crash stack, mapped from the stripped asset by matching bytes against an unstripped
  rebuild: `worker` > `pipeline` > `Ctx.run` > `std.process.spawn` > `Io.Threaded.spawnPosix` >
  `Environ.createPosixBlock` > `strlen`. With libc linked, std keeps the startup `envp` array and its length
  (`start.zig`) for every spawn and for the stderr scan (`NO_COLOR`, so `std.debug.print` too). glibc's `unsetenv`
  shifts that same array in place; SDL3's `Wayland_ShowWindow` unsets `XDG_ACTIVATION_TOKEN` when the compositor
  has `xdg_activation_v1` (KWin does and sets the token when it starts an app; WSLg's Weston has neither, so WSL
  never saw it). Std then reads a NULL entry. `host.ownEnviron`, first in both mains, hands libc a heap copy of the
  array to edit. Second effect of the same snapshot: `setenv("ZIG_GLOBAL_CACHE_DIR")` never reached the build's
  tools on Linux (they used `~/.cache/zig`); it now goes in `init.environ_map`, passed to every `Ctx.run`.
  Reproduced in WSLg with an `LD_PRELOAD` shim that `unsetenv`s the token after `SDL_CreateWindow`.
- Headers (issue #49, 2026-12-20): SteamOS ships SDL3, libEGL and libGLESv2 (with their unversioned `.so` links) but
  strips all of `/usr/include`, and making the root writable to add them takes `passwd`, `steamos-readonly disable`,
  pacman keyring setup and `pacman -S sdl3 libglvnd`. The build now takes SDL3's headers from the SDL mingw zip and the
  Khronos EGL/GL ES headers from ANGLE's zip on Linux too (both are plain headers: ANGLE's `eglplatform.h` uses
  `void *` native types on Linux unless `USE_X11`, so no X11 headers either). Headers from SDL 3.4 against SteamOS's
  3.2.18 library are fine: SDL keeps its ABI and the code calls nothing newer (the link would fail if it did). The
  launcher's pre-check looks for `libSDL3.so`, `libEGL.so`, `libGLESv2.so` in `/usr/lib/x86_64-linux-gnu`,
  `/usr/lib64`, `/usr/lib`; Debian and Ubuntu put those links only in the `-dev` packages.
- Release asset (2026-12-21): a browser download, like the actions artifact zip, drops the exec bit, so players had
  to `chmod +x`. The release now also has `otogi-xunchain-linux-x86_64.tar.gz`, packed in the Linux job while the bit
  is set; Dolphin's **Extract here** keeps it, and a double-click starts the launcher after KDE's one "launch this
  file?" prompt. The bare file stays: launchers already out there self-update from `asset_name`, and `swapIn` sets
  the bit itself. Checked on the SteamOS VM: Extract here, double-click, Launch, Build the game with the defaults.
