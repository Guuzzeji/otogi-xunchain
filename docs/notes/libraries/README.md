# Library notes

One note per library or tool the game and launcher depend on: what it does here, why it was picked, how it is pinned
and built, where it is used, and its gotchas.

"The original roadmap" is the plan the project started from, `docs/ROADMAP.md`, since deleted: read it with
`git show 229673a:docs/ROADMAP.md`.

- [zig.md](zig.md): Zig 0.17.0 and `zig cc`/`zig c++`: the build, the host language and the C/C++ compiler.
- [xboxrecomp.md](xboxrecomp.md): the vendored static recompilation toolkit, a git subtree of v0.16 in `xboxrecomp/`.
- [angle.md](angle.md): ANGLE (EGL and OpenGL ES 3 over Direct3D 11) on Windows, from Sneak King's pinned zip.
- [sdl3.md](sdl3.md): SDL 3.4.20 on Windows and the system SDL3 on Linux: window, events, gamepads, GL ES context.
- [rmlui.md](rmlui.md): RmlUi 6.3, the UI library for the launcher and the game's menus (replaced Dear ImGui).
- [freetype.md](freetype.md): FreeType 2.14.3, the font engine RmlUi builds with.
- [python-and-capstone.md](python-and-capstone.md): the lifter's Python 3 and Capstone, the dev `.venv` and the launcher's pinned downloads.
- [shippori-mincho-font.md](shippori-mincho-font.md): the bundled Shippori Mincho B1 Bold heading font and its fontTools subset.
- [mesa-and-system-libs-linux.md](mesa-and-system-libs-linux.md): Linux system SDL3, EGL, GL ES (Mesa) and fontconfig, and the SteamOS header fix.
- [xaudio2.md](xaudio2.md): XAudio2, the toolkit's Windows audio backend, and SDL3 audio on Linux.
