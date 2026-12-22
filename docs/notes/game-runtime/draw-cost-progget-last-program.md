# Draw cost: program lookup tries the last program first

Area: game-runtime · Status: fixed · Issues: #2
Stages: m001 (opening) · Updated: 2026-12-21

## Summary
`progGet` scanned the whole program list for every draw. It now tries the program the previous draw used first. Measured 16.1 to 16.0 guest ms a frame.

## Symptom
Part of the draw cost in `draw-cost.md`.

## Where
- Host: `src/gl_hle.zig` `progGet`: the last-used index, tried first.

## Cause
Most draws use the program of the draw before, but the lookup walked the list from the start.

## Fix
Commit `5e94eea` (Cut draw cost and draw on a second thread (issue #2) (#6)):
```zig
 fn progGet(k: *const Key) ?*Prog {
-    for (progs.items) |*p| if (std.mem.eql(u8, std.mem.asBytes(&p.key), std.mem.asBytes(k))) return if (p.prog != 0) p else null;
+    // Most draws use the program of the draw before.
+    const S = struct {
+        var last: usize = 0;
+    };
+    for (0..progs.items.len + 1) |n| {
+        const i = if (n == 0) S.last else n - 1;
+        if (i >= progs.items.len) continue;
+        const p = &progs.items[i];
+        if (!std.mem.eql(u8, std.mem.asBytes(&p.key), std.mem.asBytes(k))) continue;
+        S.last = i;
+        return if (p.prog != 0) p else null;
+    }
```

## Tested
Guest ms a frame on the development PC, d3d11, scale 1 (see `draw-cost.md`).

## Details
- 16.0: `progGet` tries the last program first.

## Open
None recorded.
