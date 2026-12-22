# Downloads: fetch before translating, three tries, resume by stamp

Area: launcher · Status: fixed · Issues: #1
Stages: none · Updated: 2026-12-21

## Summary
The build's packages (ANGLE, SDL3, RmlUi, FreeType, Python, Capstone) download before the lift, each with three tries, so one failed request no longer stops the run in the compile step.

## Where
- `setup/main.zig`: the fetch step (`zig build --fetch`), the Python and Capstone download, the retry loop.
- `build.zig`: the packages `--fetch` pulls.

## Fix
Commit `84684ed` (Setup: fetch the build's packages before translating, retry downloads):
```zig
        var attempt: u32 = 1;
        while (true) : (attempt += 1) {
            if (c.run(c.work, &.{ zig, "build", "--fetch" })) break else |e| {
                if (e == error.Cancelled or attempt == tries) return e;
```

## Details
Downloads (issue #1, "stops when IMG-GUI cannot be fetched"): already front-loaded. Step 3 runs `zig build
--fetch` (ANGLE, SDL3, RmlUi and FreeType: the game's menus are RmlUi too),
step 4 Python and Capstone, all before the lift; each is tried 3 times, finished downloads are kept by hash and
steps by stamp, so Try again resumes.
