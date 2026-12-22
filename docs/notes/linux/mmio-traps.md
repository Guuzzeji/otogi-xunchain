# Trapped MMIO on x86-64 Linux (RECOMP_AC97_READY)

Area: linux · Status: fixed · Issues: PR #38 · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
The first DirectSound register access (AC'97) killed the game on x86-64 Linux, because the MMIO decoder only
read Win32 `CONTEXT`. It now also takes a `ucontext_t` from the SIGSEGV handler.

## Symptom
Launching on x86-64 Linux, the game died at the first DirectSound register access (AC'97 ready check,
`RECOMP_AC97_READY`).

## Where
- Decoder: `xboxrecomp/src/platform/mmio_decode.h` `mmio_ctx_t`, `mmio_emulate`, `mmio_get_reg` / `mmio_set_reg`.
- Hooks: `xboxrecomp/src/apu/apu_mmio_hook.c` `apu_hook_handle_mmio`, `xbox_PosixMmioFault` (x86-64 Linux arm).
- Signal handler: `src/main.zig` (SIGSEGV/SIGBUS, calls `xbox_PosixMmioFault`; `vehHandler` is the Windows path).

## Cause
The decoder only understood the Win32 CONTEXT layout; the Details bullet has the source wording.

## Fix
Commit `28c6b46` (Build and run the game natively on Linux): the decoder takes an `mmio_ctx_t`, which is a CONTEXT
on Windows and a `ucontext_t` on Linux.
```c
typedef PCONTEXT mmio_ctx_t;     // Windows
typedef ucontext_t *mmio_ctx_t;  // Linux
```
```zig
/// Linux's vehHandler: SIGSEGV/SIGBUS. Trapped hardware registers are decoded
...
    if (xbox_PosixMmioFault(uc, fault) != 0) return;
```

## Details
- Trapped MMIO (RECOMP_AC97_READY): xboxrecomp only decoded faulting x86-64 instructions from a Win32 CONTEXT, so on x86-64 Linux the first DirectSound register access killed the game. `platform/mmio_decode.h` now takes an `mmio_ctx_t` (CONTEXT or `ucontext_t`, gregs indices hard-coded), and the APU hook, the AC'97 write trap (emulated, as on arm64; no trap-flag step) and `xbox_PosixMmioFault` cover x86-64 Linux. `src/main.zig` installs a SIGSEGV/SIGBUS handler that calls it, else prints the crash report (exe offset for `addr2line`).

## Open
- The emulated AC'97 write trap has no trap-flag step (as on arm64).
