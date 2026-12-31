<p align="center"><img src="docs/img/banner.jpg" alt="The Otogi logo on red brocade fading into Raikoh under a lightning strike in the Floating Tomb" width="100%"></p>

# Otogi XUnchain: Otogi: Myth of Demons on PC, natively recompiled from the Xbox

*Otogi: Myth of Demons* (FromSoftware, 2003) was an original Xbox exclusive that never left the console. **Otogi XUnchain** is a PC port made by static recompilation: the game becomes a native Windows program (and, still being tested, a native Linux one) with widescreen, high frame rates and up to 4x resolution. **No emulator:** every function in the game's `default.xbe` is translated from x86 to C and compiled for your PC, with a small model of the Xbox around it.

**This repo and its download contain no game code.** You build the game from a dump of your own disc, and the launcher, `otogi-xunchain.exe`, does all of it for you. The only game content shipped is three menu images the launcher uses for its own look.

<p align="center"><a href="https://recomplauncher.com/game/otogi-xunchain"><picture><source media="(prefers-color-scheme: dark)" srcset="https://recomplauncher.com/assets/press/launcher/badge-light.svg"><img alt="Get it on RecompLauncher" src="https://recomplauncher.com/assets/press/launcher/badge-dark.svg" height="48"></picture></a></p>

## Features

- Native Windows program, no emulator; a native Linux version too ([still being tested](#linux-and-steam-deck))
- 2x to 4x internal resolution, 16:9 widescreen with the HUD and menus kept in place
- Frame interpolation up to your monitor's refresh rate (the game logic stays at its native 30)
- Sharper textures at a distance (anisotropic filtering) and a wider field of view, if you want them
- Modern controls: Xbox, PlayStation and Switch pads, the right stick turns the view the usual way, a mouse camera
- A pause menu with every setting (F10, or Back+Start on a controller), built for controllers and the Steam Deck
- A launcher that builds the game, edits its settings, shows your saves, and updates it from here

<table>
<tr>
<td><img src="docs/img/sea-of-fire.jpg" alt="Sea of Fire: fighting over lava"></td>
<td><img src="docs/img/sealed-palace.jpg" alt="Sealed Palace: chains and blue stonework"></td>
</tr>
<tr>
<td><img src="docs/img/forest-of-wind.jpg" alt="Forest of Wind: magic glow under a pink sky"></td>
<td><img src="docs/img/inner-sanctum.jpg" alt="Inner Sanctum: a fireball in the castle halls"></td>
</tr>
<tr>
<td><img src="docs/img/spirit-wood.jpg" alt="Spirit Wood"></td>
<td><img src="docs/img/ethereal-palace.jpg" alt="Ethereal Palace"></td>
</tr>
<tr>
<td><img src="docs/img/title.jpg" alt="Title screen in 16:9"></td>
<td><img src="docs/img/stage-menu.jpg" alt="Main menu in 16:9"></td>
</tr>
</table>

## Play it

You need:

- Windows 10 or 11, 64-bit, or Linux (see [Linux and Steam Deck](#linux-and-steam-deck)).
- Your own **Otogi: Myth of Demons, USA** disc, dumped: a disc image (`.iso`, redump or XISO) or a folder of its files (with `default.xbe`). Only the USA version works. A dump that differs from the known good one gets a warning, but you can still build.
- About 5 GB of free disk space. 16 GB of RAM is best; less works, the build just takes longer.
- A controller is recommended. Keyboard and mouse work too.

Then:

1. Download the launcher (the `.exe`) from [Releases](https://github.com/Guuzzeji/otogi-xunchain/releases/latest). Put it in the same folder as your `.iso` and it finds the disc on its own.
2. Run it and open **Install**. Check that your disc image has a tick (**Change...** picks another) and where the game will go, then press **Build the game**. It takes about 10 minutes.
3. When Install says **Otogi is installed**, go to **Play** and press **PLAY**. The launcher copies itself into the install folder: start it from there from now on.

<p align="center"><img src="docs/img/launcher-install.png" alt="The launcher's Install page: the disc image Otogi (USA).iso verified, the install folder, and a red Build the game button" width="49%"> <img src="docs/img/launcher.png" alt="The launcher's Play page: the Otogi logo, a red PLAY button, the version, and tiles for what's new, saves and settings" width="49%"></p>

The build downloads what it needs (Zig, Python and a few libraries, each checked against a pinned hash) into the install folder; nothing is installed anywhere else on your PC. If a step fails or you stop it, build again and it carries on where it stopped.

The launcher also has:

- **Settings:** every option, with its explanation, saved as you change it.
- **Saves:** your saved games, where they are (`%LOCALAPPDATA%\Otogi`, on Linux `~/.local/share/Otogi`), and a backup button.
- **What's new:** every release's notes. When a new one is out, **Update** downloads it and rebuilds the game from the files you already have (no disc needed); settings and saves stay. The version button beside **PLAY** switches to any other release, older too.
- **Install > Manage the install...:** open the folder, build again, or uninstall (your saves and settings stay).
- **Help & logs:** the game's and the build's logs, and buttons to report a bug or ask a question.

With a controller: the d-pad moves, A opens or selects, B goes back, LB and RB switch tabs and pages, and the right stick scrolls the page or the log you are on.

### With a recomp launcher

Already use [RecompLauncher](https://recomplauncher.com) or [Quiver](https://quiverlauncher.com)? Both can install Otogi XUnchain, build it, start it and keep it up to date, from version 0.16.0 on:

1. Search for **Otogi XUnchain** in the launcher and install it.
2. Pick your `.iso`, or the folder with your disc's files, when it asks for your copy of the game. The build takes about 10 minutes.
3. Press Play. RecompLauncher starts the game directly; Quiver opens our launcher first, where you press **PLAY** (its settings can skip that). The main settings are on the game's page, and all of them are in the pause menu.

Your saves are then kept inside the launcher's folder for the game, in `recompdata/saves`. To bring saves you already have, start the game there once, close it, and copy the `UDATA` folder from `%LOCALAPPDATA%\Otogi` (on Linux `~/.local/share/Otogi`) into it.

### Linux and Steam Deck

The same launcher and game, built for Linux and drawn with your system's OpenGL ES (Mesa). **Settings** > **Graphics** > **Graphics backend** > **Vulkan (Zink)** draws the game with Vulkan instead, through Mesa's Zink driver; if your system has no Vulkan driver the game says so in `otogi.log` and uses OpenGL ES.

> [!WARNING]
> **Linux is still being tested.** It has run in WSL2 on Windows 11 and in a SteamOS virtual machine, not yet on a real Linux PC or Steam Deck, and controllers on Linux are untested. If you try it, please [open an issue](../../issues/new/choose) for anything that breaks, or say how it went in [Discussions](../../discussions), with your distro, GPU and `setup.log` or `otogi.log`.

You need, besides the disc, space and RAM above:

- 64-bit x86 Linux with SDL 3.2 or newer (SteamOS, Ubuntu 25.04+, Debian 13, Fedora 42+, Arch and the like).
- SDL3, EGL and OpenGL ES. **SteamOS has them: install nothing.** Some distros only ship the files the build links against in their dev packages; the launcher tells you if one is missing:
  - Ubuntu and Debian: `sudo apt install libsdl3-dev libegl-dev libgles-dev fontconfig`
  - Fedora: `sudo dnf install SDL3-devel mesa-libEGL-devel mesa-libGLES-devel fontconfig`
  - Arch: `sudo pacman -S sdl3 mesa fontconfig`

Then:

1. Download the launcher (the `.AppImage`) from [Releases](https://github.com/Guuzzeji/otogi-xunchain/releases/latest) (on the Steam Deck, in Desktop Mode).
2. Right-click it, **Properties** > **Permissions**, and allow it to run as a program. Then double-click it. If it does not open, get the `.tar.gz` instead: **Extract here**, then double-click `otogi-xunchain-linux-x86_64`. With your `.iso` in the same folder, it finds the disc on its own.
3. As on Windows: **Install**, **Build the game**, then **PLAY**. Start the launcher from the install folder from then on; the game is `otogi` there.

No file dialog (the desktop portal or `zenity`)? Choose **Type the paths instead** on Install. In WSL, start the launcher with `GALLIUM_DRIVER=d3d12` in front so Mesa uses your GPU.

## Controls

On a controller, buttons work by position as on the Xbox (the bottom face button is A on every pad). Pads can be plugged in or swapped while playing.

| Action | Controller | Keyboard | Mouse (`mouse_camera = 1`) |
|---|---|---|---|
| Move | Left stick | W A S D | |
| Camera | Right stick | I J K L | Move the mouse |
| Jump | A | Z | |
| Small attack | B | X | Left button |
| Spell | X | C | Side button 1 |
| Great attack | Y | V | Right button |
| Lock-on | LT or LB | 1 | Middle button |
| Dash | RT or RB | 3 | Side button 2 |
| Game menu | Start | Enter | |
| D-pad | D-pad | Arrow keys | |
| **Pause menu** (settings, quit) | **Back + Start together** | **F10** | |
| Debug menu | | F1 | |
| Window / fullscreen | | Alt+Enter | |

Every key, controller button and mouse button can be rebound, in the launcher's Settings or in game from the pause menu. The **Keyboard** tab shows a keyboard with each key's job written on it and the controls listed below; the **Controller** tab shows a controller with each button's job beside it. The key or button of the control you select lights up on the picture. Choose a control and press the new key or button (Esc cancels); mouse buttons are under the keyboard. A key or button another control has swaps with it, and each tab's **Reset** puts its part of the table above back. The camera settings are on the **Camera** tab. The choices are the `key_*`, `pad_*` and `mouse_*` lines of `settings.ini`. Esc, F1, F10 and Alt cannot be bound, and the pause menu always uses the controller's own buttons.

In the pause menu: the d-pad or arrow keys move, A or Enter selects, B or Esc goes back, LB/RB or Q/E switch tabs. While no menu is open the game holds the mouse pointer for the camera; F10 lets it go.

## Settings

<p align="center"><img src="docs/img/pause-menu.jpg" alt="The pause menu over a stage: Resume, Settings, Quit to launcher and Quit to desktop down the left, the game dimmed on the right" width="49%"> <img src="docs/img/pause-settings.jpg" alt="The pause menu's Settings: Display, Graphics, Camera, Keyboard, Controller and Other tabs, with window mode, fullscreen resolution and internal resolution" width="49%"></p>

Change them in the launcher's **Settings** page or in game from the pause menu; both edit `settings.ini` beside the game, which has a comment on every line. Most apply at once in game; the rest say "applies after restart". The main ones:

| Setting | Values |
|---|---|
| `window` | 0 window, 1 borderless (default), 2 fullscreen |
| `resolution` | fullscreen only, such as `1920x1080`; empty keeps the desktop's |
| `scale` | internal resolution, 1 (640x480, original) to 4 |
| `widescreen` | 1 = 16:9, 0 = original 4:3 |
| `framerate` | 0 = monitor refresh, 30 = original |
| `logic_fps` | **experimental**: how often a second the game itself moves on: 30 = original, 60 or 72 for quicker controls and smoother moves; set it back to 30 if something misbehaves |
| `vsync` | 1 on, 0 off |
| `gfx` | Windows: `d3d11`, `vulkan` or `gl`. Linux: `vulkan` (through Mesa's Zink); anything else is OpenGL ES |
| `texture_filter` | 0 = original, 1 = trilinear, 4 / 8 / 16 = anisotropic (sharper ground at a distance) |
| `fov` | field of view in stages, times the game's own: 1 to 1.4 |
| `cam_invert` | 1 = modern right stick, 0 = original |
| `cam_invert_y` | 1 = inverted look (flips the right stick's up/down) |
| `cam_speed` | how fast the camera turns, times the game's own: 1 to 3 |
| `mouse_camera` | 1 = the mouse turns the camera, 0 = off |
| `show_mouse` | 0 = pointer hidden while a controller is connected, 1 = always shown |
| `metrics` | 0 off, 1 frames per second, 2 also frame time, draws, backend and resolution |
| `metrics_corner` | 0 top right, 1 top left, 2 bottom right, 3 bottom left |

Each line can also be set as an environment variable with a `RECOMP_` prefix (`RECOMP_SCALE=4`), which wins over the file.

## Status

All 29 stages load and play: menus, intro cutscenes, combat, magic, death and restart, saves and sound. Each stage was entered, played briefly and died in, with nothing crashing. A full playthrough start to finish has not been done yet.

Known issues:

- Only the USA disc is supported. *Otogi 2: Immortal Warriors* is a different game and is not supported.
- Linux is new: real Linux PCs, the Steam Deck and controllers on Linux are untested (see [above](#linux-and-steam-deck)).

This recomp was built with a lot of help from AI (see [How AI was used](#how-ai-was-used)) and there are still bugs we haven't found. Every report helps.

## Reporting bugs and asking questions

- **[Issues](../../issues/new/choose)** are for things that are broken: a crash, a graphics glitch, broken sound or controls, anything that plays differently from the Xbox, or the build failing on your disc. The launcher's **Report on GitHub** button (Help & logs) opens one for you. Attach `otogi.log` from the game folder (or `setup.log` if the build failed).
- **[Discussions](../../discussions)** are for everything else: questions in [Q&A](../../discussions/categories/q-a), wishes in [Ideas](../../discussions/categories/ideas), clips and screenshots in [Show and tell](../../discussions/categories/show-and-tell).

Not sure which? Start a discussion; if it turns out to be a bug, it gets moved to an issue.

## How it works

1. **Lift.** The [xboxrecomp](https://github.com/sp00nznet/xboxrecomp) toolkit (vendored in `xboxrecomp/`) finds the game's roughly 6,200 functions and turns each into C.
2. **Runtime.** The toolkit's libraries stand in for the Xbox kernel, audio processor and USB pads.
3. **Graphics.** The game's Direct3D 8 calls are replayed on OpenGL ES 3: [ANGLE](https://chromium.googlesource.com/angle/angle) on Direct3D 11, Vulkan or OpenGL on Windows, Mesa on Linux (its OpenGL ES driver, or Zink for Vulkan).
4. **Host.** Zig: the boot, window and input, function overrides, widescreen, and the launcher; the menus are [RmlUi](https://github.com/mikke89/RmlUi). Everything builds with `zig build`; no Visual Studio needed.

The details are in [`docs/`](docs/README.md): [how the code fits together](docs/notes/CODEBASE.md), and notes on every finding and fix.

## Building from source

Needs Zig 0.17.0 and Python 3 with `capstone`, plus your disc image; on Linux also the packages under [Linux and Steam Deck](#linux-and-steam-deck). Lift the game first ([the lift pipeline](docs/notes/toolchain/lift-pipeline.md)), then:

```
zig build          # otogi.exe (otogi on Linux; needs the lifted C in src/recomp/gen)
zig build setup    # otogi-xunchain.exe (otogi-xunchain on Linux), the launcher
zig build test
```

A sibling project: [Sneak King recomp](https://github.com/Guuzzeji/sneaky-whopper-recomp).

## How AI was used

To be upfront: this recomp was made with heavy use of AI. [Claude Code](https://claude.com/claude-code) wrote most of the project's own code (the Zig host, the graphics layer, the function overrides, widescreen, input and the launcher) and did much of the reverse engineering and debugging, working from logs, traces and screenshots of the running game. A human directed the work, played the game, checked the results and decided what shipped.

AI makes mistakes that look right, and a recomp has thousands of places for one to hide. The game has been playtested, but expect bugs. If you find one, [open an issue](../../issues/new/choose): that is the best way to make this recomp better.

## Thank you

This project would not exist without [xboxrecomp](https://github.com/sp00nznet/xboxrecomp) by Ned Heller ([@sp00nznet](https://github.com/sp00nznet)) and its [contributors](xboxrecomp/CONTRIBUTORS.md). The toolkit does the hard part: parsing the XBE, lifting thousands of x86 functions to C, and standing in for the Xbox kernel, audio and controllers. Building on it put a full native port within reach of a small fan project, and fixes made for one game help every other game recompiled with it.

If you enjoy playing Otogi on PC, please support xboxrecomp: star the repo, report toolkit bugs there, contribute fixes, or join the [sp00nznet recomp Discord](https://discord.gg/CRpzGWZFcu).

## License

The project's own code and docs are under the [MIT License](LICENSE). The vendored toolkit (`xboxrecomp/`), RmlUi, FreeType and the Shippori Mincho font (`setup/assets/`, SIL OFL 1.1) keep their own licenses; the controller picture (`setup/assets/art/pad.png`) is from Kenney's Input Prompts (CC0); the notices for the launcher and the game (both use RmlUi, FreeType and the font) are in `setup/assets/THIRD-PARTY-NOTICES.txt`. Portions of this software are copyright © 2026 The FreeType Project (www.freetype.org). All rights reserved. The screenshots in `docs/img/` show FromSoftware's game.

---

*Otogi: Myth of Demons is a trademark of FromSoftware, Inc. This is an unofficial fan preservation project, not affiliated with FromSoftware or Sega. You must own the game.*
