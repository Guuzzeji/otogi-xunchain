# Docs

- [ROADMAP.md](ROADMAP.md): milestones, decisions and open checks.
- [notes/CODEBASE.md](notes/CODEBASE.md): how the codebase works: what each part owns, how a frame and a build flow.
- [notes/TEMPLATE.md](notes/TEMPLATE.md): the template for a new note.
- `img/`: screenshots for the README.

## Notes, by area

One topic per file; each folder's `README.md` lists its notes. Write new ones with the `notes` skill
(`.claude/skills/notes/SKILL.md`).

- [notes/core-game/](notes/core-game/README.md): how the game's own code runs on the host: boot, disc reads, input,
  camera, audio, saves, movie, map pushbuffers, fog; guest functions and addresses.
- [notes/game-runtime/](notes/game-runtime/README.md): bugs seen while playing and their fixes, one per file
  (stages, effects, draw cost, the render thread).
- [notes/renderer/](notes/renderer/README.md): the D3D8 to GL ES layer, widescreen, frame interpolation, texture
  filtering, the shader cache and list.
- [notes/ui/](notes/ui/README.md): the in-game menus on RmlUi: pause menu, F1 debug menu, cheats, metrics overlay.
- [notes/launcher/](notes/launcher/README.md): `otogi-xunchain`: build pipeline, disc dumps, pages, updates.
- [notes/linux/](notes/linux/README.md): the Linux and SteamOS port.
- [notes/toolchain/](notes/toolchain/README.md): the lifter, game data, REA, versions, CI and releases.
- [notes/libraries/](notes/libraries/README.md): each dependency: what it does here, why, how it is pinned.

Searching: `grep -ril "<function, address, setting or issue #>" docs/notes`.
