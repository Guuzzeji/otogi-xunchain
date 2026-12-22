# Draw cost: DirectSound APU register accesses faulting into the register model

Area: game-runtime · Status: fixed (byte accesses and computed addresses still trap) · Issues: #2
Stages: m001 (opening) · Updated: 2026-12-21

## Summary
DirectSound's APU register accesses faulted into the register model about 200 times a frame. The lifter now emits direct calls for a dword at a fixed APU address. Measured 15.2 to 13.3 guest ms a frame.

## Symptom
About 200 faults a frame in the APU register window, 6 of every 7 from one voice-volume routine.

## Where
- Guest: APU register window `0xFE800000`-`0xFE87FFFF` (288 lifted sites); voice-volume routine (6 of every 7 faults).
- Toolkit: `xboxrecomp/tools/recomp/lifter.py` `_apu_reg`, `_fmt_mem_read`, `_fmt_mem_write`: emits `xbox_apu_rd32` / `xbox_apu_wr32`.
- Toolkit: `xboxrecomp/src/apu/apu_mmio_hook.c` `xbox_apu_rd32`, `xbox_apu_wr32`.
- Settings / env: `RECOMP_APU_TRACE` (only sees the trapped accesses).

## Cause
The lifter left each dword access to the APU window as a plain memory access, which faults into the register model. DirectSound writes several voice registers a frame.

## Fix
Commit `5e94eea` (Cut draw cost and draw on a second thread (issue #2) (#6)):
```python
+def _apu_reg(op):
+    """A dword at a fixed address in the MCPX APU register window.
+
+    Those go straight to the register model: left as a plain access, each one
+    faults into it, and DirectSound writes several a voice every frame.
+    Anything else in the window (a computed address, a byte) still traps.
+    """
+    return (op.mem_size == 4 and not op.mem_base and not op.mem_index
+            and getattr(op, "mem_seg", None) != "fs"
+            and 0xFE800000 <= (op.mem_disp & 0xFFFFFFFF) < 0xFE880000)
```
```c
+uint32_t xbox_apu_rd32(uint32_t va)
+{
+    return (uint32_t)mcpx_apu_mmio_read(g_apu_state, va - 0xFE800000u, 4);
+}
+
+void xbox_apu_wr32(uint32_t va, uint32_t value)
+{
+    mcpx_apu_mmio_write(g_apu_state, va - 0xFE800000u, value, 4);
+}
```

## Tested
Guest ms a frame on the development PC, d3d11, scale 1 (see `draw-cost.md`); the lifter has a test file `xboxrecomp/tools/recomp/test_lifter_apu_reg.py`.

## Details
- 13.3 (from 15.2 the day it was measured): DirectSound's APU register accesses call the register model instead of faulting into it. About 200 faults a frame, 6 of every 7 from one voice-volume routine. The lifter emits `xbox_apu_rd32`/`xbox_apu_wr32` for a dword at a fixed address in 0xFE800000-0xFE87FFFF (288 sites); two byte accesses and anything computed still trap. `RECOMP_APU_TRACE` only sees the trapped ones.

## Open
Two byte accesses and anything computed still trap (see Details).
