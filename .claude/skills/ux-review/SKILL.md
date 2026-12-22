---
name: ux-review
description: Review the launcher's and the game menus' UX before a PR, by screenshots of every page and state on Windows and Linux - missing icons (boxes), unreadable or cut-off text, focus a pad cannot see or reach, cluttered pages, unclear main actions, broken states. Use after any change to setup/ui, src/ui, theme.rcss, the launcher's or menus' Zig/C++ drawing code, fonts or icons, and when the user asks for a UX or design review.
---

# UX review: launcher and game menus

The launcher is SteamOS-first: a pad on a 1280x800 Deck is the main way it is used, a mouse on a desktop
the second. The bar is Steam's Big Picture and Apple's apps: each screen shows only what the player needs
right now, the one important action stands out, and nothing is broken or unexplained.
**Look at real screenshots of every page and state.** Reading markup is not a review: a missing glyph,
a clipped line or a lost focus ring only shows in pixels.

## 1. Automatic checks first

- `zig build test`: includes `logic.zig`'s icon test (every MDL2 icon in `launcher.rml` and `main.zig`
  has a Linux symbol in `logic.icon_map`, and the symbol is in `icon_charset`). An icon added anywhere
  else, or markup set without `setRml`, is not covered: grep for `&#xE` and `ui_set(` in what changed.
- `OTOGI_UI_LOG=<file>` while running: RmlUi's warnings (unknown properties, bad markup). Must be empty.

## 2. Screenshots: every page, every state, both systems

**Windows**: [`shot.ps1`](shot.ps1) starts the launcher, sizes it to 1280x800 dp, posts keys and saves
PNGs with `PrintWindow` (never a screen grab: it can catch other windows). Run it from a folder that looks
like an install (copy `otogi-xunchain.exe` and the tracked `settings.ini` into a scratch folder and add
an empty `otogi.exe`), so the launcher shows a built game without touching the real one:

```powershell
& .claude/skills/ux-review/shot.ps1 -Exe <scratch>\otogi-xunchain.exe -Out <scratch>\shots `
  -Steps @("shot:play", "key:down", "key:down", "key:enter", "wait:400", "shot:install", "key:esc", "key:down", "key:enter", "wait:400", "shot:settings")
```

Steps: `shot:<name>`, `key:<up|down|left|right|enter|esc|tab|space|hex VK>`, `wait:<ms>`, `click:<x>,<y>`.
Pages from the list, top to bottom: Play, Install, Settings, Saves, What's new, Help, Quit.

- `OTOGI_CONSOLE=1`: the SteamOS Game Mode layout (no title bar).
- No pad here? Build once with `win_pad()` (`setup/window.cpp`) also true when an env var is set, to see
  the hint bar and the pad's start focus; **revert it before committing**.
- `OTOGI_RELEASES_URL=http://127.0.0.1:9/` shows the "GitHub unreachable" state of What's new and Play.

**Linux**: build in WSL as the `vm-testing` skill says, run the launcher in WSLg (`GALLIUM_DRIVER=d3d12`),
and capture its window with [`cap-title.ps1`](cap-title.ps1) `-Title "Otogi XUnchain"` (WSLg adds
" (Ubuntu)" to titles and replaces the window when it goes fullscreen; the script finds it again).
Linux draws the icons from a system font: **this is where missing icons show up**. For anything
Deck-specific, also the SteamOS VM (`vm-testing`): its fonts differ from Ubuntu's.

States to reach, not just pages: Install before a disc is chosen, with a bad disc, building, failed, done;
a toast; the version list open; the quit question (with and without a build running); Settings on each
tab; empty Saves; release notes failing to load.

## 3. What to look for in each screenshot

**Broken**
- Boxes or blanks where an icon or character should be (check Linux, and the version picker, the Saves
  rows and the tiles: markup built in Zig, not just `launcher.rml`).
- Text cut off, overlapping, or running out of its card at 1280x800 and at a large size (4K, or
  `OTOGI_CONSOLE=1` fullscreen, where dp = height / 800).
- A control that does nothing, or a state that shows stale text from an earlier state.

**Pad and focus** (SteamOS first)
- The focused control is always visible (gold ring or gold left edge), and after every action the focus is
  somewhere sensible: entering a page lands on its first control (not a text field), B returns to the
  list row, a hidden control never keeps the focus.
- Every control is reachable with the d-pad and nothing traps it (dialogs keep it inside on purpose).
- The hint bar matches what A, B and LB/RB do right now.
- Targets are big enough for a thumb on a Deck: 40 dp tall or more.

**Clarity** (Apple-like)
- One main action per screen, and it is the strongest element (PLAY crimson, else a gold primary). Other
  actions are quieter: plain buttons, then `.link`s.
- Only what this state needs: no logs, paths or technical detail until they help (a failure, or the player
  asks). Problems in red with what to do next; warnings in gold; good news short.
- Words a player understands: say what happens, not how it works inside.
- Consistent with the pause menu: same rows, tabs, hints, colours (`theme.rcss`).

**Motion**
- Pages, menus and toasts animate in; nothing flickers, jumps or animates forever except PLAY's
  focused pulse and the current build step.

## 4. Report and fix

List each finding with its screenshot name, page, state and platform, most serious first (broken, then pad,
then clarity). Fix what is clearly wrong; ask about taste calls. After fixing, take the same screenshots
again and look at them: a fix is checked only when seen.
