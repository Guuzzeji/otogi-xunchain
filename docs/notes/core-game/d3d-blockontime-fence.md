# D3D BlockOnTime (`sub_000FA2A0`) sees every fence as done

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
BlockOnTime spins until the GPU semaphore reaches the fence. Nothing runs the pushbuffer, so the semaphore was never written. The host now points the semaphore at the device's own fence counter.

## Where
- Guest: `sub_000FA2A0`: D3D BlockOnTime(fence, flags).
- Host: `src/manual.zig` (`D3D_DEVICE_PTR`; the D3D device pointer is at `0x1051C8`).

## Fix
Fix 3 of the boot fixes (see [boot-fixes.md](boot-fixes.md)):

3. `sub_000FA2A0` (D3D BlockOnTime): GPU semaphore (device+0x30) points at the fence counter (device+0x2C), so every fence reads as done. Device pointer is at `0x1051C8`.

Commit `54c7c1f` (M2 (part): boot to the title/attract loop):
```zig
export fn sub_000FA2A0() void {
    const dev = mem32(D3D_DEVICE_PTR).*;
    mem32(dev + 0x30).* = dev + 0x2C;
    g_eax = mem32(dev + 0x2C).*;
    g_esp += 12; // ret 8
}
```

## Details
- Doc comment in the commit: `D3D BlockOnTime(fence, flags): spins until the GPU semaphore (*(device+0x30))`, "reaches the fence. Nothing executes the pushbuffer, so nothing ever writes the" "semaphore. Point it at the device's own fence counter (device+0x2C) instead".
