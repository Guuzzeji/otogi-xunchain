# Dirty disc message on streamed reads (issue #14)

Area: core-game · Status: fixed · Issues: #14 · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
Any failed streamed read showed the disc-error message. The cause was the toolkit opening files with FILE_FLAG_NO_BUFFERING, which Windows then holds to the host disk's sector and alignment rules. The host now opens files without it.

## Where
- Guest: `sub_0007BEF0` (read at offset; 2 KB bounce buffer `sub_00070980`), `sub_0007BDD0` (one aligned read), `sub_0007BD80` (stamps `0x13C260C`), vtable `0x175D74`+0xC8 of the object at `0x13C25F8`, disc-error loop `0x40600` -> `sub_000137D0`.
- Host: `xboxrecomp/src/kernel/kernel_file.c` (file open; NO_BUFFERING removed).
- Strings: `menu.msg` id `0x1770`.

## Symptom
- Dirty disc message on the main thread (seen, black screen with the message).

## Cause
The toolkit passed NO_BUFFERING on to Windows, which then enforces the host disk's rules: offset/length in its sector size, buffer aligned to its driver's alignment mask. Otogi reads into 16-byte-aligned heap buffers (e.g. `0x01DAB7F0`, `0x0131A7B0`, moving as the heap churns) at 2048 offsets.

## Fix
Commit `f0f4b00` (Fix the dirty disc message; open files without host no-buffering):
```c
-            flags_and_attrs |= FILE_FLAG_NO_BUFFERING;
+        /* FILE_NO_INTERMEDIATE_BUFFERING is not passed on as
+         * FILE_FLAG_NO_BUFFERING. The title meets the console's rules for it
+         * (2048-byte DVD sectors, a 4-byte-aligned buffer), not the host
+         * disk's: Windows then wants the offset and length in the host's
+         * sector size and the buffer aligned as that disk's driver asks.
+         * Otogi streams into 16-byte-aligned heap buffers at 2048-byte
```
The failing read goes through the disc-error loop `sub_000137D0`; the overlapped read that feeds it is in [async-io-default.md](async-io-default.md).

## Tested
- This PC's NVMe asks 4 bytes (buffer+1 fails with error 87, +4 works), so it never failed here, and 15 save-list round trips did not show it. Simulating a 32-byte rule on these reads gave the message at once.

## Details
- Dirty disc (issue #14). Every streamed read goes through `sub_0007BEF0` (read at offset; a 2 KB bounce buffer
  `sub_00070980` for an unaligned head and tail) and `sub_0007BDD0` (one aligned read; E_FAIL at once unless the
  buffer is 4-byte aligned and offset/length are 2048 multiples; a failed read is retried until 15 s after
  `sub_0007BD80` stamped `0x13C260C`). Any failure calls vtable `0x175D74`+0xC8 of the object at `0x13C25F8`,
  i.e. the disc-error loop `0x40600` -> `sub_000137D0`, on the reading thread: the main thread shows a black
  screen with the message (seen); a stream thread would draw it over a menu that keeps going (the issue's
  screenshot, not seen here). The text is `menu.msg`
  id 0x1770 (entries: u16 id, u16 group, u32 byte offset, u32; UTF-16 text).
  The files are opened `FILE_FLAG_OVERLAPPED | FILE_FLAG_NO_BUFFERING`. The toolkit passed NO_BUFFERING on to
  Windows, which then enforces the host disk's rules: offset/length in its sector size, buffer aligned to its
  driver's alignment mask. Otogi reads into 16-byte-aligned heap buffers (e.g. `0x01DAB7F0`, `0x0131A7B0`,
  moving as the heap churns) at 2048 offsets. This PC's NVMe asks 4 bytes (buffer+1 fails with error 87,
  +4 works), so it never failed here, and 15 save-list round trips did not show it; a disk that asks 32
  bytes, or 4096-byte sectors, fails whenever the heap hands out such a buffer. Simulating a 32-byte rule on
  these reads gave the message at once. `kernel_file.c` now opens without NO_BUFFERING (POSIX never used
  O_DIRECT).

## Open
- The stream-thread case (the message drawn over a menu that keeps going, the issue's screenshot) is not reproduced here.
- Disks that ask 32-byte alignment or use 4096-byte sectors are untested on real hardware.
