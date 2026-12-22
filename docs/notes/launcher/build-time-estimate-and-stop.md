# Build time estimate and the Stop button (job object)

Area: launcher · Status: reference · Issues: none
Stages: m006 · Updated: 2026-12-21

## Summary
Setup shows a per-step time estimate before and during a build, and Stop kills the build's whole process tree through a job object with KILL_ON_JOB_CLOSE.

## Where
- `setup/main.zig` `step_secs`: the per-step seconds used for the estimate.
- `setup/main.zig` `makeJob`: the job object that holds the tools.
- `setup/main.zig` `stopBuild`, `cancel`: the Stop path.

## Fix
Commit `fcdf8f2` (M6: setup exe, in-game debug menu, v0.6.0):
```zig
/// fast connection (setup.log stamps each step; 8 min 15 s in all; extract is 5 s from a
/// warm cache, so 20 here). Steps already done count 0.
/// ponytail: fixed guesses; scale by the measured speed if they prove far off.
const step_secs = [_]f32{ 1, 20, 1, 20, 2, 230, 240, 1 };
```

Commit `fcdf8f2` (M6: setup exe, in-game debug menu, v0.6.0):
```zig
/// Tools and everything they start live in one job. KILL_ON_JOB_CLOSE: when
/// setup exits (or is closed mid-build) they all die with it.
fn makeJob() void {
    job = CreateJobObjectA(null, null);
    var info: [144]u8 = @splat(0); // JOBOBJECT_EXTENDED_LIMIT_INFORMATION
    std.mem.writeInt(u32, info[16..20], 0x2000, .little); // BasicLimitInformation.LimitFlags = KILL_ON_JOB_CLOSE
    if (job) |j| _ = SetInformationJobObject(j, 9, &info, info.len); // JobObjectExtendedLimitInformation
}
```

## Details
Time estimate: per-step seconds from a measured first run (`step_secs` in `setup/main.zig`): extract 5 s (warm
cache; 20 assumed), source 1 s, Zig 19 s, Python 1 s, lift 231 s (disasm 189 s), compile 238 s; 8 min 15 s in all.
Steps already stamped count 0; the compile counts 2.5x under 16 GB of RAM. Before a run setup shows the total for
what is left; during it, time left and elapsed.

Stop: the main button turns into "Stop the build" (click twice). Tools run in a job object (KILL_ON_JOB_CLOSE);
Stop terminates the job, so zig's compiler children die too, and closing setup mid-build does the same. Extract and
downloads run in-process and finish their step first. Tested: stop during the compile left no processes.
