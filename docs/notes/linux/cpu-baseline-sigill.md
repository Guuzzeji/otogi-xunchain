# SIGILL on the Steam Deck from AVX-512 in the launcher (CPU baseline)

Area: linux · Status: fixed · Issues: #43 (PR #46) · Stages: none (milestone M8) · Updated: 2026-12-21

## Summary
The 0.13.0 Linux launcher carried the GitHub runner's AVX-512 and died of SIGILL on the Steam Deck (Zen 2). Linux now
builds for the baseline x86-64 CPU, and CI and the release check every launcher for non-baseline instructions.

## Symptom
The 0.13.0 Linux launcher died of SIGILL on the Steam Deck (Zen 2) before any window, at `vmovups %zmm0` (AVX-512F)
in `main`.

## Where
- `build.zig`: the Linux default target `.{ .cpu_model = .baseline }`; `-Dcpu=native` opts in.
- `.github/check-baseline.sh`: objdump scan, fails on any non-baseline instruction.
- `.github/workflows/ci.yml` and `release.yml`: run the check on both launchers.

## Fix
Commit `bd2d55e` (Build the Linux launcher for any x86-64 CPU, not the runner's): Linux gets the baseline CPU.
```zig
const target = b.standardTargetOptions(.{ .default_target = if (b.graph.host.result.os.tag == .windows) .{ .cpu_arch = .x86_64, .os_tag = .windows, .abi = .gnu } else .{ .cpu_model = .baseline } });
```
Commit `038ca08` (Check every launcher instruction is baseline x86-64, not just ymm/zmm): the check script, added to CI and the release.
```bash
# check-baseline.sh FILE...: fail if a launcher (ELF or PE) holds an instruction beyond baseline
# x86-64 (SSE2), which a CPU without it stops on with "Illegal instruction".
```

## Tested
2026-12-21: `check-baseline.sh` found 0 such instructions in 600k Linux and 621k Windows instructions.

## Details
- CPU target (issue #43, 2026-12-05): the 0.13.0 Linux launcher died of SIGILL on the Steam Deck (Zen 2) before any window, at `vmovups %zmm0` (AVX-512F) in `main`; the asset held 5894 zmm instructions. `build.zig` gave Linux the default target `.{}`, which is the building machine's CPU, so the release carried the GitHub runner's AVX-512. Windows never had this: naming `cpu_arch` makes Zig pick the baseline model. Linux is now `.{ .cpu_model = .baseline }` (still the host OS and ABI, so the system SDL3/EGL are found): plain x86-64, SSE2, for the launcher and the game the player builds alike, as on Windows; `-Dcpu=native` opts in. CI and the release run `.github/check-baseline.sh` on both launchers: every instruction `objdump` lists, not just ymm/zmm registers (the first check, which an `x86_64_v2` build with 1300-odd SSE4/POPCNT instructions passed). It fails on any VEX or EVEX instruction, AVX-512 mask register, SSE3/SSSE3/SSE4.x/SSE4a, POPCNT, LZCNT, TZCNT, MOVBE, CX16, BMI1/2, ADX, AES, SHA or RDRAND (2026-12-21: 0 in 600k Linux and 621k Windows instructions). Tests and the `xiso`/`pe` tools stay on `b.graph.host` (never shipped).
