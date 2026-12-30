---
name: pr
description: Open or update a pull request with this repo's template, a tested change, and a demo the user can judge without pulling and playing - a short video or screenshots taken through the otogi MCP tools. Also merges one when the user says so. Use whenever the user asks to open, update or merge a PR, or to put a change up for review.
---

# Pull requests the user can review by looking

The user reads the PR and watches its demo instead of building and playing. So the PR must show the change, and say
plainly what was not checked.

## 1. Before

1. `git fetch origin`, then read all of `git log --oneline origin/main..HEAD` and `git diff origin/main...HEAD`: the PR
   describes the whole branch, not the last commit. Behind main? Merge `origin/main` in first.
   Uncommitted files that are not part of this work: leave them and say so.
2. Test what changed: `zig build test`; for the game the `game-testing` skill; for the launcher or menus `ux-review`;
   for Linux `vm-testing`. Run independent ones at the same time.
3. Run `notes`, and `readme` if players notice the change.
4. Never commit the disc's files, `src/recomp/gen/`, logs or the demo itself.

## 2. The demo

| Change | Show |
|---|---|
| Movement, animation, effects, camera, combat | a clip of 5 to 15 s |
| A still picture: textures, widescreen, HUD | screenshots |
| The game's own menus | `screenshot`, or a clip if it is a transition |
| Our menus (F10, F1) | `own_menus_picture` |
| The launcher | `.claude/skills/ux-review/shot.ps1` |
| Sound, speed | the numbers, under Testing: clips have no sound |
| Nothing to see: docs, CI, refactors | none; write "No demo: nothing visible changes" |

With the `otogi` MCP tools (`game-testing` says how to use them):

1. Build this branch: `zig build -p logs/e2e/build`. An old build shows the old game.
2. `start(level=..., settings={"scale": 2})`, `step` or `place` to just before the moment, then
   `clip("60 lup, 4 b, 90")`. Start about a second early. For a change to interpolation use `per_tick=2`.
   `replay(to_tick)` goes back for another take.
3. **A fix shows before and after**, with the same `start` and the same inputs in both. The old build: a worktree at
   `git merge-base origin/main HEAD`, with `src/recomp/gen` lifted for that commit, and `zig build -p <this
   checkout>/logs/e2e/build-before` there; then `start(build="logs/e2e/build-before", ...)`. If the old build cannot be
   made, show only the after and say so.
4. **Look at every picture and at the stills `clip` returns.** The change must be visible in them, and nothing else
   wrong. If you cannot see it, neither can the user: take it again, closer or longer. Never attach one you have not
   looked at, or claim it shows something it does not.
5. Copy the files to names that say what they are (`before.mp4`, `after.mp4`) in the scratchpad folder.

No MCP tools here (they load when a session starts in a checkout with `.mcp.json`)? The same from Python in
`tests/e2e`: `Session(...).clip(path, parse_inputs("60 lup"))`, with `OTOGI_EXE` set to the build.
The repo is public and so is what is attached: only the game or launcher in it, no desktop, names or folders.

## 3. Write it

Copy `.github/pull_request_template.md` into a file in the scratchpad and fill it in. Keep its headings and all four
Release boxes.

- **Title**: like the commit subjects: short, imperative, plain English.
- **Summary**: what a player would notice, then why. `Fixes #N` only if it is really fixed, else `Refs #N`. Levels by name.
  The demo goes at its end under `### Demo`: a line on what to look at, the level and inputs, then the files.
- **Testing**: what was run and the result, with numbers and the PC. End with **Not tested**.
- **Changelog**: unless the box is none, an entry under `## [Unreleased]` in `CHANGELOG.md`, written for players.
- **Release**: exactly one box. minor: a new feature or setting. patch: fixes and speedups. major: breaks saves or
  settings. none: docs, CI, refactors, tools. Never touch `.version`.

- **Assignee**: always the person who creates the PR, and first: `--assignee @me`. Add others only if the user names
  them, after that, with `gh pr edit <n> --add-assignee`.
- **Labels**: at least one, only from `gh label list`; do not make new ones without asking.
  - Kind, one: `bug` (a fix), `enhancement` (a feature, setting or tool), `documentation` (only docs or notes).
    A speedup may have just `performance`.
  - Area, each that fits: `graphics`, `audio`, `input`, `performance`, `setup` (launcher, disc, building), `accessibility`.
  - Not on PRs: the labels for issues (`confirmed`, `needs info`, `fixed in next release`, `duplicate`, `wontfix`,
    `good first issue`, `help wanted`).

## 4. Open it

From the folder with the demo files, as the body names them `./after.mp4`:

```sh
git push -u origin HEAD
gh pr create -R Guuzzeji/otogi-xunchain --head <branch> --base main --title "..." --body-file body.md --assignee @me --label bug --label graphics --attach ./before.mp4 --attach ./after.mp4
```

- In the body a picture is `![what it shows](./after.png)` and a video `![](./after.mp4)`; `gh` swaps in the uploaded
  address. One not named in the body goes at its end. At most 10 MB each.
- If an upload fails the PR is still made: add the file with `gh pr edit <n> --attach`, do not create another.
- Read it back: `gh pr view <n> --json body,url,labels,assignees,author`. Each file must have become a
  `github.com/user-attachments` address, the author must be the first assignee, and the labels must be there. The same when
  updating an older PR: add what is missing with `gh pr edit <n> --add-assignee <author> --add-label ...`.
- `gh pr checks <n> --watch` in the background. Fix what fails.
- Not ready (little play time, an open question)? `--draft`, and say why in the Summary.

A later push that changes what is seen needs a new demo: put it in the body in place of the old one, and update
Testing. Start from the body as it is on GitHub, as the user may have edited it.

Give the user the link, what the demo shows, and what was not tested.

## 5. Merge: only when the user says so

1. Checks green. `gh pr list --base <branch>`: if another PR is stacked on this one, first
   `gh pr edit <other> --base main`, or it may be closed when the branch goes.
2. `gh pr merge <n> --merge`. **Not `--delete-branch`**: that deletes the local branch too, and those stay.
3. GitHub deletes the remote branch by itself (a repo setting). Check: `git fetch --prune origin`, then
   `git ls-remote --heads origin <branch>` prints nothing. If it is still there and the PR says MERGED,
   `git push origin --delete <branch>`.
4. Leave the local branch and its worktree (`clean-up` handles those). Merging releases nothing: the user runs that.
