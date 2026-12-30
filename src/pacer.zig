//! The running cost of one in-between frame (gl_hle.zig's fr_pass_ms).
const std = @import("std");

/// The average after one game frame's sample, or after a game frame that
/// showed no in-between (null). One slow pass (a shader compiling) counts as
/// one period at most, and the average falls while no in-between runs: it is
/// only measured inside the loop it gates, so it would otherwise stay high
/// and hold the game at 30 shown frames for the rest of the run.
pub fn cost(avg: f64, sample: ?f64, period: f64) f64 {
    const s = sample orelse return avg * 0.9;
    return avg + (@min(s, period) - avg) * 0.1;
}

/// Where the next game frame's period starts, given when this one was due and
/// when it showed: on the grid while it was less than `slack` late, so the
/// next come early and the game catches up; from now after a longer stall.
pub fn anchor(now: f64, due: f64, slack: f64) f64 {
    return if (now - due < slack) due else now;
}

test "a hitch inside the slack is caught up, a stall is not" {
    try std.testing.expectEqual(1000, anchor(1030, 1000, 100)); // a swap two refreshes late at 60 steps
    try std.testing.expectEqual(1500, anchor(1500, 1000, 100)); // a loading stall
    try std.testing.expectEqual(1030, anchor(1030, 1000, 1000.0 / 60.0)); // what one period of slack lost
}

test "a spike does not switch in-betweens off for good" {
    const period = 1000.0 / 30.0;
    var avg = cost(2, 500, period);
    try std.testing.expect(avg < 6);
    avg = 30; // too slow for any in-between: none runs, none is measured
    for (0..10) |_| avg = cost(avg, null, period);
    try std.testing.expect(avg < 12);
}

/// x += (target - x) / div, `max` at most: the divisor that covers as much of the way in
/// 1/s ticks as `div` did in one.
pub fn easeDiv(div: f32, s: f32) f32 {
    return if (div <= 1) div else 1 / (1 - std.math.pow(f32, 1 - 1 / div, s));
}

test "easing takes as long at any rate" {
    for ([_]f32{ 2, 4, 20 }) |div| {
        var one: f32 = 0;
        for (0..10) |_| one += (100 - one) / div;
        var two: f32 = 0;
        for (0..20) |_| two += (100 - two) / easeDiv(div, 0.5);
        try std.testing.expectApproxEqAbs(one, two, 0.01);
    }
    try std.testing.expectEqual(1, easeDiv(1, 0.5)); // snaps to the target
}

/// How many of `n` even steps for each 1/30 s fall in a tick `s` long that starts at `from`.
pub fn wholeSteps(n: f64, from: f64, s: f64) f64 {
    return @floor((from + s) * n + 1e-3) - @floor(from * n + 1e-3);
}

test "no step is lost to rounding" {
    for ([_]f64{ 60, 72 }) |hz| {
        var at: f64 = 0;
        var sum: f64 = 0;
        for (0..@intFromFloat(hz)) |_| {
            sum += wholeSteps(4, at, 30 / hz);
            at = @mod(at + 30 / hz, 1);
        }
        try std.testing.expectEqual(120, sum);
    }
}
