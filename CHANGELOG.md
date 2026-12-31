# Changelog

All notable changes to this project. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/). The version lives in `build.zig.zon`;
running the Release workflow by hand moves "Unreleased" into a new version section.

## [Unreleased]

### Added
- Install, build, start and update Otogi XUnchain from **RecompLauncher** and **Quiver**: pick your disc in the launcher
  and press Play. The main settings are on the game's page there. Saves are then kept in the launcher's own folder for
  the game (`recompdata/saves`); if you already played it through one of them, your saves are still in
  `%LOCALAPPDATA%\Otogi` (Linux: `~/.local/share/Otogi`): copy the `UDATA` folder from there into
  the new one.
- Linux: the launcher is also an **AppImage**, one file to download and open. The `.tar.gz` stays.
- Windows: the launcher also comes as a `.zip`, which is the file recomp launchers install.
- Linux and Steam Deck: **Vulkan**. Settings > Graphics > Graphics backend > **Vulkan (Zink)** (`gfx = vulkan`) draws
  the game with Vulkan, through Mesa's Zink driver, in place of OpenGL ES. It applies at the next start. If the
  system has no Vulkan driver the game uses OpenGL ES and says so in `otogi.log`. It has run in WSL2 on a software
  Vulkan driver only: not yet on a real GPU or a Steam Deck, so it is not known to be faster (discussion #62).
- **Experimental:** run the game itself at 60 or 72 steps a second instead of 30 (Discussion #44), with "Game steps a
  second" in Settings. Buttons answer sooner and moves are truly smoother, not blended. The game was made for 30, so
  enemies, effects and physics were corrected one by one to keep their speed; some may still be off. It is 30 unless you
  change it, and takes effect after a restart. If something looks too fast or slow, set it back to 30 and tell us the level.
- `frame_log = 1` in `settings.ini` writes what every frame costs, and where you were, to `logs\frames.csv`. Send it with a
  report about slow spots.

### Fixed
- Linux and Steam Deck: the full metrics overlay said "Direct3D 11" although the game draws with the system's
  OpenGL ES there; it now says "OpenGL ES", or "Vulkan (Zink)". The Graphics backend setting showed Windows's
  three choices, which did nothing on Linux; it now has Linux's own two (discussion #62).
- Stage music could go silent, or music and effects could turn into loud noise, in the middle of a stage and stay
  that way until the next stage (issue #59, reported on a Steam Deck, and most likely the same fault as #41).
  It was rare and random. The cause found is the game's sound code being run from two threads at once, so a sound
  setting could land on the wrong sound; that can no longer happen. The muted music was reproduced and is gone
  with the fix. The loud noise itself was never reproduced, so it is expected to be fixed, not proven.
  `dispatch_gate = 0` in `settings.ini` puts the old behaviour back if a problem shows up.
- The pause menu (F10, or Back+Start) now pauses the sound with the game. Before, the music played on for a few
  seconds and looping sounds such as fire never stopped. The music picks up where it left off when you resume.
- Launcher, with a controller: the logs (Install > Log, Help & logs) and pages longer than the screen could not be
  scrolled, so on a Steam Deck most of a log was out of reach. The right stick now scrolls: the page while you are on
  a button, the log once you move onto it with the d-pad (it gets a gold outline). The button hints show **RS Scroll**
  whenever there is something to scroll.
- The launcher no longer starts the game again by itself after you quit from the pause menu with a controller
  (seen on Steam Deck). The button press that confirmed the quit could reach the launcher and press Play; a button
  that is already down when the launcher comes back, or when it starts, now does nothing until it is let go.
- The thin strip at the right edge of the screen is gone: menu backgrounds stopped a pixel short of it, and on a
  16:9 screen the whole picture was one column narrow.
- In widescreen, the ripple over the title screen (after Start, New Game or Load Game) spreads over the whole picture. It
  was cut off in a straight line near the right side, then jumped.
- The thin line along the bottom of the screen is gone: the menus' lower band stopped a row short of the edge (an
  orange line under the Load and stage menus), and the title screen and main menu had a bright line under their
  black border.
- Enemies and objects near the left and right of the screen no longer pop in and out in widescreen or with a
  higher field of view (#60): the game was still deciding what to draw for a 4:3 picture.
- The debug menu's (F1) Memory and Cheats tabs open again.
- In Settings, the Keyboard tab's mouse buttons and Reset can be reached with a controller or the arrow keys, in the
  pause menu (F10) and the launcher.
- The pause menu's Keyboard tab no longer opens with its first row half hidden.

## [0.15.0] - 2026-12-22

### Added
- Rebind the controls (Discussion #40), in the launcher's Settings and in the pause menu (F10). Every keyboard key,
  every controller button and each mouse button can be set to any Xbox control: choose one and press the new key or
  button (Esc cancels). A key or button another control already has swaps with it.
  - The **Keyboard** tab shows a keyboard with what each key does written on it, and the controls below it.
  - The **Controller** tab shows a controller with what each button does beside it.
  - The key or button of the control you select lights up on the picture.
  - The pictures grow and shrink with the window, from a small window to full screen.
  - Each tab has its own Reset. Nobody's controls change unless they rebind them.
  - Esc, F1, F10 and Alt cannot be bound, and the pause menu always uses the controller's own buttons, so a bad
    binding cannot lock you out.

### Changed
- Settings has six tabs: Display, Graphics, Camera (the old Controls tab: camera and mouse pointer), Keyboard,
  Controller and Other.

## [0.14.0] - 2026-12-22

### Added
- A new pause menu (F10, or Back+Start on a controller) built for controllers and handhelds like the Steam Deck:
  Resume, Settings, Quit to launcher and Quit to desktop, in big rows down the left with the game still in view.
  Both quits ask first. Quit to launcher brings back the launcher if it is open, or starts it.
- Settings in the pause menu are split into Display, Graphics, Controls and Other tabs (LB/RB or Q/E switch).
  Each setting's description shows at the bottom only while it is selected.
- Texture filtering setting (Graphics): trilinear, or 4x, 8x or 16x anisotropic, which keeps ground and wall
  textures sharp into the distance (Discussion #45). Applies at once.
- Field of view setting (Graphics): up to 40% wider than the game's in stages (Discussion #40).
- Camera speed setting (Controls): the camera turns up to 3x as fast, with the right stick or the mouse
  (Discussion #40).
- Mouse camera (Controls, on by default): moving the mouse turns the camera, and its buttons attack (left small,
  right great), lock on (middle), cast a spell and dash (side buttons). The game holds the pointer while no menu is
  open; F10 lets it go (Discussion #40).

### Changed
- Opening the launcher while it is already open brings the open one forward instead of starting a second.
- The launcher and the pause menu have a new look taken from the game: gold on black ink, with a crimson PLAY,
  in place of the Xbox green. Pages, menus and buttons now fade and slide in.
- The launcher works like the pause menu and suits a controller or a Steam Deck better: its pages are big rows down
  the left, A opens one and B comes back, and LB/RB switch pages (in Settings, its tabs). Button hints run along the
  bottom while a controller is connected, and a controller focuses PLAY right away. Settings are split into the
  pause menu's Display, Graphics, Controls and Other tabs.
- A new Quit button at the bottom of the launcher's list asks first, and warns if the game is still building.
- In SteamOS Game Mode the launcher fills the screen without a title bar, scales to the screen, and A on a text
  field opens Steam's on-screen keyboard.
- The launcher's Install page has three tabs, so you can always go back: Status (the step and time left while
  building; "Otogi is installed" when done, with Open folder, Build again and a new Uninstall, which keeps your
  saves and settings, behind "Manage the install"; or what went wrong, with Try again, Report and the log), Build
  (your disc, the install folder and the Build button) and Log. Each shows only what it needs.
- What's new and the release notes on Play can be scrolled with a controller.

### Fixed
- Linux: the arrow on the launcher's version button and the icons on the Saves page showed as empty boxes.
- Linux: the launcher no longer crashes at "Download Zig and libraries" when started from the Steam Deck's
  desktop (KDE) or another Wayland desktop (issue #49). The game had the same crash waiting for it and is fixed too.
- Linux: the build keeps Zig's downloads in the install's `build` folder, as on Windows, instead of `~/.cache/zig`.
- Linux: the build no longer needs SDL3, EGL and GL ES development packages. On the Steam Deck (SteamOS) you
  install nothing: pick the disc and build (issue #49).
- Linux: the launcher now also comes as `otogi-xunchain-linux-x86_64.tar.gz`. Extract it and double-click the
  launcher: no `chmod +x` or terminal needed.

## [0.13.1] - 2026-12-07

### Fixed
- Waterfalls in The Green Cave and Golem's Ravine were smeared into stretched stripes; they
  now fall as on the Xbox (#42). The same fix makes Tower of Water's waterfall the game's own
  instead of our stand-in, so it now looks as it does on the console.
- The sea around the wrecked ships was a flat grey sheet; it has its waves again.
- Dash attacks (dash with light or heavy attack) no longer drop the frame rate with the Direct3D 11
  graphics backend, the default (issue #41). OpenGL and Vulkan were not affected.
- The debug menu (F1) no longer halves the frame rate while it is open, most of all with Direct3D 11
  (issue #41). Its frame time graphs look the same.
- Linux: the launcher crashed at once ("Illegal instruction") on the Steam Deck and on any
  other CPU without AVX-512. It was built for the release machine's processor; it now runs
  on every 64-bit x86 CPU, as the Windows one does.

## [0.13.0] - 2026-11-23

### Added
- A Linux version: `otogi-xunchain-linux-x86_64`, the same launcher, builds and plays the
  game natively on Linux (SDL3, OpenGL ES through Mesa), and updates itself like the Windows
  one. **Only tested in WSL2 on Windows 11 so far**: real Linux PCs, the Steam Deck and
  controllers on Linux still need testing, and feedback is very welcome. See the README for
  what to install first.

## [0.12.0] - 2026-11-23

### Added
- Settings in game: **F10**, or **Back+Start** on a controller, opens a settings page with
  every option of `settings.ini` and its explanation. The game waits while it is open.
  Frame rate, V-sync, window mode, fullscreen resolution, camera, mouse pointer, draw and
  fog distance change at once; the rest are saved and marked "applies after restart".
  Its text grows with the window, so it stays readable at 1440p and 4K. It has the
  launcher's look and controls, and works with a controller, the keyboard or the mouse.
- Metrics while playing (`metrics`, in the settings page, the launcher and the F1 menu):
  the frame rate, or also frame time, the game's own steps, draws, graphics backend and
  resolution, as small see-through text in a corner of your choice (`metrics_corner`).
  The game keeps running underneath.
- The launcher builds from a folder of the disc's files too (as an Xbox 360 or HDD rip
  leaves them): pick the `default.xbe` in it, or type the folder's path.
- Setting `cam_invert_y` (Settings > Invert camera up/down): flips the right stick's
  up/down, so pushing up looks down. Left and right stay as `cam_invert` sets them.

### Changed
- A dump of the USA disc whose `default.xbe` differs from the known good one no longer
  blocks the build: the launcher warns that it was modified or misread, and you can still
  build. A different game, or the Japanese release, is still refused.

### Fixed
- The ripple over the title screen when you press Start (as it turns grey and the
  New Game / Load Game menu comes in) shows again; nothing was drawn before (#16).
- The Crimson King's mane is crimson again (Palace of Gold and later): it drew as a dark blue or
  black shape, the colour of the stage's fog.
- The "There is a problem with the disc you are using" message that could appear in the
  menus (for example after going back and forth between the title and the save list) on
  some PCs. The game now reads its files the same way on every disk.
- Raikoh disappeared during dash attacks (dash with light or heavy attack): only the sword
  trail and his shadow showed. He now shows through the move, drawn with the game's
  fading after-image effect.
- XISOs and ISOs repacked with extract-xiso were rejected as "not the Otogi disc": the tool
  patches one byte of `default.xbe` (the media check). The launcher now recognises that
  patch, accepts the disc as verified and puts the original byte back for the build.
- Forbidden Mansion (stage 2): the path no longer flips between grass and a hard-edged
  square of dirt as the camera turns; the dirt blends softly into the grass as on the Xbox.
  The same fix applies to any map layer the game draws see-through.
- The Green Cave (stage 10): the cave has its ceiling and walls again at the start of the
  stage, instead of brown slabs with a white sky showing through the roof (issue #14).
  Other map pieces the game draws from both sides no longer go missing at some angles.
- In widescreen, the trailer that plays when you wait on the title screen no longer has
  smeared, streaky strips at the left and right: it plays at its own 4:3 shape with black
  bars at the sides (issue #9).

## [0.11.0] - 2026-11-23

### Added
- A launcher, `otogi-xunchain.exe`, replaces `otogi-xunchain-setup.exe`. Besides building
  the game from your disc, it has a Play page, a Settings page that edits every option in
  `settings.ini` with its explanation, a Saves page that lists your saved games and backs
  them up, and What's new with every release's notes. It works with a controller too.
- Updates from the launcher: when a new release is out, **Update** downloads it and
  rebuilds the game from the files you already have (the disc is not needed again).
  Settings and saves stay. This release is the last one to download by hand. The version
  list beside Play also goes back to an earlier launcher release, the same way.
- Help & logs in the launcher: the game's and the build's logs, live, with Copy and Open;
  **Report on GitHub** opens a new issue with your version and PC filled in and copies the
  log to paste into it; **Open Discussions** is for questions that are not bugs.
- Icons for the launcher (green) and the game (the logo's blue and red on black), in
  Explorer, the taskbar and the title bar.

## [0.10.2] - 2026-11-23

### Fixed
- Tower of Water's waterfall looks closer to the Xbox: bright white with fine grain at the top, thinning to
  soft streaks and mist lower down, without the bright band where its strips meet. With `framerate` above 30
  it now flows on every shown frame, not in 30-a-second steps.

## [0.10.1] - 2026-11-23

### Fixed
- Fire no longer looks like flat boxes with `framerate` above 30: torch flames and other animated sprites
  showed two halves of their animation side by side on the in-between frames.

## [0.10.0] - 2026-11-23

### Added
- The mouse pointer is hidden over the game while a controller is connected. The new setting
  `show_mouse = 1` keeps it shown; the debug menu (F1) shows it either way.

## [0.9.1] - 2026-11-23

### Fixed
- Shaders are compiled once per PC, not once per run: they are kept in a `shader_cache` folder beside
  `otogi.exe`, so the short stutters when an effect first appears do not come back after the first time.
  The folder is safe to delete.
- The game compiles the shaders it knows about before the title screen, behind a progress bar when it
  takes a moment, instead of in the middle of play.

## [0.9.0] - 2026-11-23

### Added
- PlayStation and Switch controllers work directly, without DS4Windows or Steam Input, and any
  controller can be plugged in, unplugged or swapped while playing. Rumble works on all of them.

### Changed
- The window and input now run on SDL3 (`SDL3.dll` sits beside `otogi.exe`). The picture is drawn
  the same way as before.
- The frame rate follows the monitor the window is on, also after moving it to another one.

### Fixed
- Keyboard controls work (issue #8): they were listed in the README but never reached the game.
- A controller is found whichever slot Windows gave it; before, only the first slot was read.

## [0.8.1] - 2026-11-23

### Fixed
- The game no longer stays at 30 shown frames a second after one slow moment (opening the
  pause menu, skipping a cutscene, loading a stage). It used to need a restart to get the
  higher frame rate back (issues #15 and #1).

## [0.8.0] - 2026-11-15

### Changed
- Busy scenes cost about half the CPU time they did: the second stage's 2,600-draw
  opening went from about 30 ms of work a frame to about 16 on the development PC.
  Slower laptops that dropped below 30 fps there should hold up better (issue #2).
- Drawing runs on its own thread, beside the game's. With frame interpolation on, busy
  scenes that fell short of 120 shown frames a second (the second stage's opening)
  now hold it, and the game's own work a frame dropped to a few milliseconds.
- The full-screen effects (glow, heat haze, menu tint) are copied on the graphics card
  at the render resolution instead of being read back at 640x480: sharper, and faster.
- Every merged pull request publishes its own release; the PR says how big a version step it is.

### Fixed
- Judder with `framerate` above 30: the scenery moved unevenly while the character
  looked fine. In-between frames are now drawn for the moment they are shown at,
  and when the PC cannot make them all in time it shows fewer, evenly spaced.
- `framerate = 0` follows the refresh rate of the monitor the game is on, exactly
  (a 144 Hz monitor shows 144 frames a second, was 120).
- Setup downloads everything it needs (the ANGLE and Dear ImGui libraries too) before
  translating the game, and tries a failed download three times. A network hiccup no
  longer stops the build minutes in, at the compile step.

## [0.7.0] - 2026-11-08

### Added
- Setup writes `settings.ini` next to `otogi.exe`: the version you are playing and
  what is new in it, a comment on every setting, and your own values kept when setup
  runs again.
- Settings `log` (write `otogi.log`, on by default), `cam_invert` and `debug_menu`.
- `window` setting: window, borderless or fullscreen (`resolution` sets the screen
  mode for fullscreen). Alt+Enter switches between a window and fullscreen.
  Borderless is the new default.
- README with screenshots, install steps, settings, controls and known issues; MIT license.
- Releases publish on their own when a push to main sets a new version in `build.zig.zon`.

### Changed
- The project is now **Otogi XUnchain** (github.com/Guuzzeji/otogi-xunchain), and setup
  is `otogi-xunchain-setup.exe`. The game exe, install folder and saves are unchanged.
- The game's log is `otogi.log` next to `otogi.exe` (was `logs\otogi.log`); the debug
  menu's window layout is `debug_menu.ini` there too.
- Setup's game art (title logo, Raikoh, red waves, brush stroke) is built into the
  exe, so it shows as soon as setup opens, before a disc is picked.

### Fixed
- `otogi.exe` finds `settings.ini` and `game\` in its own folder when started
  from somewhere else (setup's Play button, a shell in another folder).
- Sharp picture on scaled displays (125%, 150%, ...): the game is DPI aware, so
  Windows no longer renders it small and stretches it.
- Menus, the HUD and the game-over screen no longer turn white after the second
  stage played in a session: freed memory is now reused, so the game's textures
  keep loading.
- Stages with the glow effect (Sea of Fire, Inner Sanctum) no longer draw the world
  black: a clear of only the alpha channel cleared the whole picture.
- Game-over menu in widescreen: the still of the stage behind it fills the screen
  instead of sitting off to the left with smeared stripes and a black gap.
- No line of the scene along the top and left screen edges above letterbox bars and
  menu frames at 2x and higher.
- Setup's "Compile the game" step no longer fails on PCs without git.
- Running setup again after it was stopped while unpacking no longer fails with
  `PathAlreadyExists`.
- In the Heavens (the last stage) no longer turns white when the camera faces
  certain directions: the character after-image effect copies its own offscreen
  picture, which was skipped, so the previous frame was added back every frame.
- Tower of Water's waterfall no longer draws as white shards. Half its strips
  were culled; it is now drawn from both sides with a waterfall shader of our
  own, tuned by eye against footage of the Xbox version: solid white at the top
  of each fall, breaking into flowing streaks that fade out lower down.

## [0.6.0] - 2026-11-01

### Added
- `otogi-setup.exe`: builds the game from the player's own disc image. It checks the
  disc (SHA-1 of `default.xbe`), extracts the game files, downloads pinned Zig,
  Python and Capstone (SHA-256 checked), translates the game code to C, compiles
  it, and leaves `otogi.exe` with `settings.ini` and `game\` in the chosen folder.
  Finished steps are kept, so a rerun picks up where it stopped.
- Setup shows a time estimate before and during the build, a step checklist, and a
  Stop button that also ends the tools it started.
- Setup log (`setup.log`) with system info at the top, Copy log and Open log file
  buttons, for problem reports.
- Setup uses the game's own menu art, read from the player's disc. It remembers the
  last disc, and finds an `.iso` next to the exe.
- In-game debug menu (F1): frame rate and frame time, draw counts, cache sizes,
  pause and frame step, a memory viewer, and cheats (warp to any stage, unlock all
  stages, god mode, infinite magic, max money, give all weapons, magic,
  accessories and items).
- Version and commit in the game log, the debug menu and the setup window.

## [0.5.0] - 2026-11-01

### Added
- 2x to 4x internal resolution, 16:9 widescreen (hor+), frame interpolation up to
  the monitor's refresh rate, vsync, and `settings.ini`.

### Fixed
- Pause-menu blur, and ground mist drawing over the ground in front.

## [0.4.0] - 2026-11-01

### Added
- Playable: controller input, sound, saves, the attract movie, map meshes, fog,
  bump mapping and 30 fps pacing.

## [0.3.0] - 2026-11-01

### Added
- First pixels: the title, menus and stage 1 render through ANGLE.

## [0.2.0] - 2026-11-01

### Added
- The recompiled game boots and reaches stage 1 without graphics.

## [0.1.0] - 2026-11-01

### Added
- Zig build, the xboxrecomp toolkit, and the lifted game code linking into one exe.
