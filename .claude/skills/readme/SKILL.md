---
name: readme
description: Keep README.md right and short for players - install steps, controls, settings, features, status, known issues, screenshots - by checking each part against the code. Use after any player-facing change (a setting, a control, the launcher's pages or install flow, a feature, a platform, a fix that changes Known issues), before opening a PR for one, before a release, and when the user asks to update the README.
---

# README: what a player needs, nothing more

The README is read by players deciding to try the game and by players stuck installing or playing it. Each
part answers one question in as few words as it takes. Developer detail lives in `docs/` with one link.

## 1. Check each part against its source of truth

Read the part, then the source, and fix whatever differs:

| README part | Source of truth |
|---|---|
| Features | `CHANGELOG.md` (all released sections plus Unreleased) |
| Play it (Windows, Linux) | the launcher's pages in `setup/ui/launcher.rml` and `setup/main.zig`, release asset names in `.github/workflows/release.yml` |
| Settings table | `settings.ini` (every key, its values and comment) and `logic.known` in `setup/logic.zig` |
| Controls | `src/input.zig` (keys, Back+Start), `src/pad.zig` (pad mapping), `src/settings_menu.zig` and `src/debug_menu.zig` (menu keys), `mouse_map` |
| Status, Known issues | `docs/ROADMAP.md`, open issues (`gh issue list`), what was tested |
| Building from source | `build.zig` steps, `CLAUDE.md` Build |

Also: every relative link and image path resolves (`ls` it), and GitHub links point at
`Guuzzeji/otogi-xunchain`.

## 2. Write it short

- Write for players: what to do and what happens. No internal names (function, file) outside "How it works"
  and "Building from source".
- One idea per sentence; lists and tables over paragraphs; cut words that don't change what the reader does.
- Keep the order: banner, one-paragraph pitch, Features, screenshots, Play it, Settings, Controls, Status,
  Reporting bugs, How it works, Building, How AI was used, Thank you, License.
- Steps are numbered and start with a verb. Name buttons exactly as the UI does, in bold.
- Anything only developers need goes to `docs/notes/` (the `notes` skill) with a link from the README.

## 3. Screenshots

- Stored in `docs/img/`: JPEG for game frames, PNG for UI, about 1280 px wide, under ~300 KB each.
  Each has alt text that says what it shows.
- Launcher pages: the `ux-review` skill's `shot.ps1` (Windows) captures every page and state; pick the one
  the README talks about.
- In game: build the game (`zig build`, needs `src/recomp/gen`), run it from the repo root with a save
  (dev save: slot 02 loads to the hub), `touch logs/drawlog` writes `logs/frame_N.bmp`, or
  `RECOMP_SHOT=<frame>`. Menus: post F10 / F1 to the window (see `docs/notes/ui/`). Convert
  with PowerShell's System.Drawing or ffmpeg if installed (ask before installing anything).
- Replace a picture when what it shows changed; don't add pictures of things the text already makes clear.

## 4. Finish

- `git diff README.md`: read it as a player would. Anything you can't act on, cut.
- A README-only change is Release: none in the PR template and needs no changelog entry.
