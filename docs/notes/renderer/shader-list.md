# Shader list (src/shaders.bin): start-up program build and recording

Area: renderer · Status: reference · Issues: none
Stages: all stages (m000 to m027, m185 recorded) · Updated: 2026-11-22

## Summary
`src/shaders.bin` lists the game's GL programs so `warm()` can build them at start-up, while the game thread still waits.
Recording refreshes the list; the log says which programs were built from disk and which were compiled.

## Where
- Host: `src/gl_hle.zig` `warm()`: runs at the end of `glInit`; reads the embedded list (`@embedFile("shaders.bin")`).
- Host: `src/gl_hle.zig` `recAppend(k)`: appends a program while `RECOMP_SHADER_RECORD=1`.
- Host: `src/gl_hle.zig` `vsGlsl`: translates a vertex program's microcode; `genVs` needs its result.
- List: `src/shaders.bin`: 100-byte records (`Rec`), each a `Key` with guest shader addresses and hashes.

## Details
- Otogi makes all its shaders at start-up: 46 vertex programs and 24 pixel shaders before the title, from
  fixed addresses in its image (0x1C01C0 to 0x1D48A0). So a program can be named across runs without holding
  any game data.
- The list, `src/shaders.bin` (embedded): 100-byte records (`Rec`), each a `Key` whose shader indexes are
  swapped for the guest address and hash of each shader. `warm()` runs at the end of `glInit`, while the game
  thread still waits: it registers each record's shaders from guest memory as the game would, checks the hash
  (another disc revision is skipped, and its programs are built on first use as before) and builds the
  program. It draws a bar only when the wait passes 50 ms. The log says how many came from disk.
- Recording: run from the repo root with `RECOMP_SHADER_RECORD=1`. `warm()` then reads the list from
  `src/shaders.bin` on disk and every program the game needs that it lacks is appended. Play the stages,
  rebuild, commit the file. Changing `Key` invalidates it (a comptime size check catches a size change):
  empty the file and record again.
- A vertex program's microcode is translated the first time it is needed (`vsGlsl`), and `genVs` needs
  the result. `warm()` must call it too: without it every listed program with a vertex shader was built
  empty and the whole 3D world was missing (HUD and text still drew), with no error in the log.
- Log lines, all `[SHADER]`: cache on / off / not available, a cache folder that cannot be written (once),
  a list entry skipped with the hash found and the hash listed, one line for each program built (start-up
  or "while playing, not on the list", its time, compiled or from disk; a failed one says what it draws is
  missing) and the start-up total. A report with stutter should show "while playing" lines: those are the
  programs to record.
- State on 2026-11-22: the list holds 284 programs, recorded by warping to every stage (m000 to m027 and
  m185, a minute each, with the pad script and the `warp` cheat) on a new game. m101 and m102 cannot be
  reached by warp and are not covered, nor are cutscenes, the shop or late-game weapons and spells; what
  they need is built on first use and cached. Dev PC, empty cache: 2.0 s on D3D11, 3.0 s on GL, 0.4 s on
  Vulkan; cached: 0.4 to 0.8 s, 0.5 s, 0.1 s. D3D11 start-up time with a full cache varies run to run.

## Fix
`warm()` and the list arrived in commit `c6ab16c` (Keep compiled shaders on disk; build the listed ones at start-up):
```zig
+    warm();
+    if (shader_record and !warming) recAppend(k);
+const list_path = "src/shaders.bin";
+var warming = false;
+fn warm() void {
+    var list: []const u8 = @embedFile("shaders.bin");
+    // Key changed: the list no longer matches. Empty src/shaders.bin and record it again.
```
The vertex-program fix (`warm()` must call `vsGlsl`) has no commit found in the current history: Commit: not found.
The `[SHADER]` log lines came in commit `a7831ce` (List the whole game's shaders; log every shader build).
