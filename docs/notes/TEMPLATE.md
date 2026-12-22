# Note template

Copy this into a new file in the right folder of `docs/notes/` (see `docs/README.md`), name it for what someone
would search for (`m027-heavens-white-out.md`, `shader-disk-cache.md`), and add a line for it to the folder's
`README.md`. Keep the headings that apply and drop the rest; a reference note (how a tool or system works) often
needs only Summary, Where and Details. Write plainly, with exact names: function, address, file, setting, issue.

~~~markdown
# <What it is, in the words someone would search for>

Area: <folder> · Status: <fixed | open | known gap | reference> · Issues: <#14, discussion #18, or none>
Stages: <m001, m009, or none> · Updated: <YYYY-MM-DD>

## Summary
One or two lines: what this is and the outcome.

## Symptom
What the player or the log showed, where and when (stage, backend, frame rate, PC).

## Where
- Guest: `sub_XXXXXXXX` / `0xADDRESS`: what it is in the game.
- Host: `src/file.zig` `functionName`: what it does here.
- Settings / env: `setting_name`, `RECOMP_NAME`.

## Cause
Why it happened, with the evidence (draw log, trace, measurement).

## Fix
What changed and why this way. Then the change itself, cut down to the lines that matter:

Commit `abc1234` (<commit subject>):
```zig
// the code as committed (or the diff with +/- lines)
```

## Tested
How it was checked: stages, backends, scripts, footage compared, numbers before and after.

## Details
How it works, numbers, addresses, debug knobs: anything that does not fit above.

## Open
What is still wrong, not tried or not known; ideas for later.
~~~

Rules:
- One finding or one system per note. Add to an existing note before starting a new one.
- Code snippets carry their commit hash so a stale one can be traced; if no commit fits, say "Commit: not found".
- Measurements carry the machine and settings they were taken on.
- Link other notes by relative path (`../renderer/frame-interpolation.md`).
