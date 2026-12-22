# XAPI input HLE (XInit/XGetDevices/XInputGetState and friends)

Area: core-game · Status: fixed · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
The XAPI input calls are host stand-ins that feed `usb_gamepad_report`. Port 0 only; the pad "arrives" on the first XGetDeviceChanges, as on hardware. XAPI's own USB stack was not used.

## Where
- Guest: `sub_0016E924` XInitDevices, `E929` XGetDevices, `E94B` XGetDeviceChanges, `EA1A` XInputOpen, `EA70` XInputClose, `EA7C` XInputGetCapabilities, `EC54` XInputGetState, `ECC7` XInputSetState.
- Host: `src/input.zig` (`xbox_Input*`), `src/manual.zig`.
- Settings / env: `RECOMP_PAD_SCRIPT`.

## Fix
Fix 6 of the boot fixes (see [boot-fixes.md](boot-fixes.md)):

6. XAPI input HLE: XInitDevices `sub_0016E924`, XGetDevices `E929`, XGetDeviceChanges `E94B`, XInputOpen `EA1A`, XInputClose `EA70`,
   XInputGetCapabilities `EA7C`, XInputGetState `EC54`, XInputSetState `ECC7` (`0x16DB4C` = gamepad type). They feed
   `usb_gamepad_report` (host pads through SDL3, keyboard, `RECOMP_PAD_SCRIPT`). Port 0 only; it "arrives" on the first
   XGetDeviceChanges, as on hardware. XAPI's own USB stack hung, then crashed in `sub_000DB930`, on the toolkit OHCI model.

Commit: not found (no single commit matched `XGetDeviceChanges` or `usb_gamepad_report` in the M2 history; the input code was later reworked in `fa4dbca` and `01d2a89`).
