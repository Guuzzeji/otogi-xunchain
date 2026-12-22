---
name: notes
description: Record what was found or changed in docs/notes/ (one file per topic, from docs/notes/TEMPLATE.md) and keep docs/notes/CODEBASE.md, the map of how the codebase works, current. Use after any bug fix, reverse-engineering finding (a guest function, address or structure), measurement, new or changed subsystem, file added/moved/removed, or debug knob; before opening a PR; and when the user asks to write something down or update the notes.
---

# Notes: write findings down where the next person (or AI) will search

`docs/notes/` holds the project's knowledge, one topic per file, in folders by area. A note is for someone
who greps a function name, an address, a stage or a symptom and needs the whole story in one file:
what was seen, where in the code, why, the change, how it was checked, what is still open.

## 1. Find the place

Folders (each has a `README.md` listing its notes; `docs/README.md` lists the folders):

- `core-game/`: how the game's own code works: boot, disc I/O, input, camera, audio, saves, movie, guest
  functions, addresses and structures.
- `game-runtime/`: one note per bug seen while playing and its fix (stages, effects, performance).
- `renderer/`: the D3D8 to GL ES layer, widescreen, interpolation, filtering, shaders.
- `ui/`: the in-game menus (RmlUi): pause menu, F1 debug menu, cheats, metrics overlay.
- `launcher/`: `otogi-xunchain`: build pipeline, pages, settings, saves, updates.
- `linux/`: the Linux and SteamOS port.
- `toolchain/`: the lifter, game data, REA/Ghidra, versions, CI and releases.
- `libraries/`: each dependency: what it does here, why it was picked, how it is pinned.

Search before writing: `grep -ril "<function|address|setting|issue #>" docs/notes`. If a note covers the topic,
add to it (a new dated paragraph under the right heading) instead of starting another. A new folder only for a
new area that would hold several notes; add it to `docs/README.md` and the list above.

## 2. Write the note

Copy `docs/notes/TEMPLATE.md`. Name the file for what someone would search for (`m009-green-cave-ceiling.md`,
`shader-disk-cache.md`). Fill:

- The header line: area, status (fixed / open / known gap / reference), issues, stages, date (absolute).
- Symptom, Where (guest `sub_XXXXXXXX`/address and host file + function), Cause with its evidence, Fix.
- **The code change itself** under Fix: the lines that matter from `git show <hash> -- <file>` (at most
  ~30), with `Commit \`<hash>\` (<subject>):` above. Before the commit exists, paste the diff and add the hash
  after committing (`git commit --amend` is fine on an unpushed branch). Only code that is really in git.
- Tested: stages, backends (d3d11 / vulkan / gl, Linux), numbers before and after with the machine they came
  from. Open: what is not done or not known.

Then add one line for it to the folder's `README.md`.

Style: plain sentences, exact names (function, address, file, setting, env var, issue). Facts, not plans;
dates absolute. Don't paste lifted C or game data.

## 3. Keep the codebase map current

`docs/notes/CODEBASE.md` says what each part of the repo owns and how a frame and a build flow. After a
change, check:

- `git diff --stat main...HEAD --diff-filter=ADR` (added, deleted, renamed files): each one is in the map,
  or the map's line for its folder still describes it.
- A new thread, stage of the frame or build step, or a moved responsibility: fix "A frame" / "A build".
- A new setting or env var: "Settings" still holds; the `readme` skill covers the player-facing side.

## 4. Check the notes still point at real things

For each note you touched, and any note naming code you changed:

```
grep -ohE '`(src|setup|seeds|xboxrecomp)/[^` ]+`' docs/notes -r | sort -u | tr -d '`' | while read f; do [ -e "${f%%:*}" ] || echo "missing: $f"; done
```

Function names a note quotes should still grep in `src/` or `setup/`; if one was renamed, update the note.

## 5. Other files

- `CLAUDE.md` points here; `docs/ROADMAP.md` gets a line when a milestone's status changes.
- Player-facing change (settings, controls, install, features)? Run the `readme` skill too.
