# Disc dumps: accepted sources and the default.xbe check (checkXbe)

Area: launcher · Status: reference · Issues: #11, discussion #3
Stages: m006 · Updated: 2026-12-21

## Summary
Setup takes a redump ISO, an XISO or an extracted disc folder, and checks the game's default.xbe so the lift runs on the verified bytes; it refuses other games and warns on a mismatched Otogi dump.

## Where
- `setup/logic.zig` `checkXbe`: the hash and media-patch check, returns `Xbe` (match, media_patched, other_dump, refused).
- `setup/main.zig` `copyTree`: copies an extracted folder into `game\`.
- `src/xiso.zig`: XISO reading.
- `otogi-setup-iso.txt` beside the exe: the last ISO that checked out.

## Fix
Commit `0420ac3` (Accept XISOs, extracted disc folders and unknown USA dumps):
```zig
/// What a disc's default.xbe is. extract-xiso (XISOs, repacked HDD rips) turns
/// the media check's `jge` into `jmp` (one byte); that is undone in `data` when
/// it gives back the redump's exact bytes.
pub fn checkXbe(data: []u8) Xbe {
    if (std.mem.eql(u8, &sha1Hex(data), xbe_sha1)) return .match;
    if (std.mem.indexOf(u8, data, "\xE8\xCA\xFD\xFF\xFF\x85\xC0\xEB")) |i| {
```

## Details
The last disc image that checked out is remembered in `otogi-setup-iso.txt` beside the exe; without one, setup
tries the first `.iso` beside the exe.

Dumps (issue #11, discussion #3; `checkXbe` in `setup/logic.zig`). Sources: a redump ISO (XDVDFS at 0x18300000),
an XISO (at 0; `Image.open` already tried that base), or a folder of the disc's files (picked as the folder or its
`default.xbe`; copied with `copyTree`). `default.xbe` is then one of: the redump's (SHA-1 `abf12bb6...`); the
same with extract-xiso's media patch, which XISOs and repacked HDD rips carry: `E8 CA FD FF FF 85 C0 7D`
(`call; test eax,eax; jge`) at file offset 0xD5955 becomes `... EB` (`jmp`), the only byte that differs in the
owner's XISO (SHA-1 `25f42754...`); setup undoes it in memory, the hash then matches, and the restored file
goes into `game\` so the lift is the verified one; any other bytes with the certificate's title ID 0x46530002
and a game region with North America (bit 0): a warning, the build goes on (a player's mismatched dump built and
played); anything else (another game, region 2 = Japan) is refused.
