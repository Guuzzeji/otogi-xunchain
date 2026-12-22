# Boot log file and the watchdog dump

Area: core-game · Status: reference · Issues: none · Stages: none (milestone M2) · Updated: 2026-12-21

## Summary
The host writes `otogi.log` beside the exe, and `RECOMP_WATCHDOG_SECS` dumps the guest registers and stack when the game hangs.

## Where
- Host: `src/main.zig`: log file and watchdog.
- Settings / env: `log` (settings.ini; `log = 0` turns it off), `RECOMP_WATCHDOG_SECS=N`.

## Details
- Log: `otogi.log` beside the exe, i.e. in the working directory (stdout and stderr); `log = 0` in settings.ini turns it off. Watchdog: `RECOMP_WATCHDOG_SECS=N` prints guest regs and stack.
