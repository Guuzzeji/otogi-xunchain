# nv2a ack thread holding a CPU core

Area: game-runtime · Status: fixed · Issues: none
Stages: all · Updated: 2026-12-21

## Summary
The toolkit's nv2a ack thread spun on `Sleep(0)` and held a core. It now sleeps 1 ms (a toolkit patch).

## Symptom
CPU use: one core held by the ack thread even while idle. Found with the sampler (see Details).

## Where
- Toolkit: `xboxrecomp/src/kernel/xbox_memory_layout.c` `nv2a_ack_thread`: the yield loop.
- Settings / env: none.

## Cause
`nv2a_ack_thread` (`xbox_memory_layout.c`) looped on `Sleep(0)` and held a core.

## Fix
Commit `227377a` (M4: 30 fps pacing, bump mapping, render-target depth, ack-thread CPU):
```c
-        Sleep(0);  /* yield; the waiter is spinning on another core */
+        /* 1 ms, not Sleep(0): a yield loop held a whole core for nothing.
+         * With timeBeginPeriod(1) a waiter on GET or a busy bit loses at most
+         * that much. */
+        Sleep(1);
```

## Tested
Not recorded.

## Details
- CPU: the toolkit's `nv2a_ack_thread` (`xbox_memory_layout.c`) looped on `Sleep(0)` and held a core; it now sleeps 1 ms (toolkit patch). Found with the sampler: `type nul > logs\sample` samples every thread for 3 s and logs the hot functions with the nearest return address into the exe. System DLL functions get names; code in the exe shows as its page address (SymFromAddr does not resolve it from the sampler, not yet looked into).

## Open
None recorded.
