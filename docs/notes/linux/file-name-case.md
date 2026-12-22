# File name case on Linux (fold_case, xbox_translate_path)

Area: linux · Status: fixed · Issues: PR #38 · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
The disc keeps its file-name case but the game asks for lower case, so on a case-sensitive file system the lookup
misses. On POSIX, `xbox_translate_path` now matches each missing path component ignoring case.

## Symptom
The title asks for `d:\media\font14.xpr`; the disc has `media/FONT14.xpr`. The nine `d:\sfx\*.dds` misses below
are the same kind of request.

## Where
- `xboxrecomp/src/kernel/kernel_path.c` `xbox_translate_path` (POSIX): calls `fold_case` on the host path.
- `xboxrecomp/src/kernel/kernel_path.c` `fold_case`: walks each component, `stat` first, then a case-insensitive `dirent` scan.

## Fix
Commit `28c6b46` (Build and run the game natively on Linux): `fold_case` runs on the host path, from the first component
after the base folder.
```c
static void fold_case(char* path, size_t from)
{
    struct stat st;
    char* comp = path + from;

    if (stat(path, &st) == 0)
        return;
    while (*comp == '/') comp++;
    while (*comp) {
        char* end = strchr(comp, '/');
        char saved = end ? *end : '\0';
        DIR* d;
        struct dirent* de;
        int found = 0;

        if (end) *end = '\0';
...
        fold_case(host_path_buf, strlen(base_dir) + (sub_dir ? strlen(sub_dir) : 0));
```

## Details
- File names: the disc keeps its case (`media/FONT14.xpr`), the title asks for `d:\media\font14.xpr`. `kernel_path.c`'s POSIX `xbox_translate_path` folds each missing component to the entry that matches ignoring case (`fold_case`); unmatched tails keep the title's spelling, for creates. The nine `d:\sfx\*.dds` misses happen on Windows too.
