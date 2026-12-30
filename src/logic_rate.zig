//! logic_fps (experimental): the game steps 60 or 72 times a second instead of 30.
//! Otogi has its own step length, a float at 0x1C008C in 1/30 s: 1.0 on NTSC, 1.2 on a
//! 50 Hz PAL console. Timers and animation multiply by it, so 30/hz there keeps the
//! game's speed; what moves by a fixed amount a tick is corrected by the hooks below.
//! Only a level (0x42DE0) runs at that rate, its loading too, as models and the player's table
//! take the step from there. The title, menus, story and game over are loops of their own that
//! move by a fixed amount a turn: they stay at 30. At 30 every hook passes through.
//! docs/notes/core-game/logic-60fps-patch.md has the list and the measurements.
const std = @import("std");
const d3d = @import("d3d.zig");
const pacer = @import("pacer.zig");

const STEP = 0x1C008C;

/// Now, and in play.
pub var hz: f64 = 30;
pub var play: f64 = 30;
/// A tick's length in 1/30 s.
pub var step: f32 = 1;
pub var on = false;
/// The hooks correct what ignores the step. RECOMP_LOGIC_RAW=1: they do not, which is the
/// xemu patch as it is, for tests to compare with.
var fix = false;
/// Whether 30 Hz work is due this tick: true 30 times a second.
pub var beat = true;
/// How many so far.
var beats: u32 = 0;
var phase: f64 = 0;
/// `phase` before this tick.
var from: f64 = 0;

/// After settings.ini is read, before the game starts.
pub fn init() void {
    const e = std.c.getenv("RECOMP_LOGIC_FPS") orelse return;
    const want = std.fmt.parseFloat(f64, std.mem.span(e)) catch return;
    if (!(want > 30)) return;
    set(want);
    std.debug.print("[LOGIC] {d:.0} steps a second (experimental){s}\n", .{ play, if (raw()) ", nothing corrected" else "" });
}

/// Also from the test harness, mid-game: from one same moment, how do the rates differ?
/// The player's table keeps the step it was loaded with then.
pub fn set(want: f64) void {
    play = std.math.clamp(want, 30, 240);
    on = true;
}

fn raw() bool {
    return std.c.getenv("RECOMP_LOGIC_RAW") != null;
}

fn turn(to: f64) void {
    @atomicStore(f64, &hz, to, .monotonic); // the render thread paces by it
    step = @floatCast(30.0 / hz);
    d3d.setf(STEP, step);
    fix = hz > 30 and !raw();
    phase = 0;
}

/// Where Swap returns to in a question box: a loop of its own, inside a level too.
const QUESTION = 0xB0046;
var in_level = false;

/// A level from its loading to its end.
extern fn sub_00042DE0_gen() void;
export fn sub_00042DE0() void {
    if (!on) return sub_00042DE0_gen();
    in_level = true;
    turnTo(play);
    sub_00042DE0_gen();
    in_level = false;
    turnTo(30);
}

/// The story told before and after play, a loop of its own.
extern fn sub_0001B8B0_gen() void;
export fn sub_0001B8B0() void {
    if (!on) return sub_0001B8B0_gen();
    in_level = false;
    turnTo(30);
    sub_0001B8B0_gen();
    in_level = true;
    turnTo(play);
}

fn turnTo(want: f64) void {
    if (want != hz) turn(want);
}

/// Every Swap, on the game thread. `caller`: where it returns to, which tells the loops apart.
pub fn tick(caller: u32) void {
    if (!on) return;
    turnTo(if (in_level and caller != QUESTION) play else 30);
    d3d.setf(STEP, step); // over what start-up (0x11140) wrote
    from = phase;
    phase += step;
    beat = phase >= 1 - 1e-6;
    if (beat) {
        phase -= 1;
        beats +%= 1;
    }
}

extern threadlocal var g_esp: u32;
extern threadlocal var g_eax: u32;
extern threadlocal var g_ecx: u32;

/// The n-th stack argument of a guest function, at its entry.
fn arg(n: u32) u32 {
    return g_esp + 4 + n * 4;
}
fn scale(at: u32, by: f32) void {
    d3d.setf(at, d3d.memf(at) * by);
}

// ── The player ──────────────────────────────────────────────────────────────

/// The player's update (player). Its time-in-state (+0xA864) advances by a constant 1.0
/// (0x8C75C), and the jump reads its height off that clock (0x8C190).
extern fn sub_0008C730_gen() void;
export fn sub_0008C730() void {
    if (fix) {
        const t = d3d.mem32(arg(0)) + 0xA864;
        d3d.setf(t, d3d.memf(t) - (1 - step));
    }
    sub_0008C730_gen();
}

/// How far the player goes this tick. The stage's wind (0x1D8E0C) is a way a tick.
extern fn sub_0008E710_gen() void;
export fn sub_0008E710() void {
    const wind = d3d.ptr(0x1D8E0C)[0..12];
    const was = wind.*;
    if (fix) for (0..3) |i| scale(0x1D8E0C + @as(u32, @intCast(i)) * 4, step);
    sub_0008E710_gen();
    wind.* = was;
}

/// Add to the player's magic (amount). The steady drain (0x821D5) passes a fixed amount a
/// tick; the other callers scale theirs.
extern fn sub_00081100_gen() void;
export fn sub_00081100() void {
    if (fix and d3d.mem32(g_esp) == 0x821DA) scale(arg(0), step);
    sub_00081100_gen();
}

// ── Enemies: the movement helpers they share ────────────────────────────────

/// Ease a number to a target (ptr, target, div, max).
extern fn sub_000684A0_gen() void;
export fn sub_000684A0() void {
    easeArgs(true);
    sub_000684A0_gen();
}
/// The same for an angle.
extern fn sub_00068520_gen() void;
export fn sub_00068520() void {
    easeArgs(true);
    sub_00068520_gen();
}
/// The same without a limit (ptr, target, div).
extern fn sub_00068620_gen() void;
export fn sub_00068620() void {
    easeArgs(false);
    sub_00068620_gen();
}
fn easeArgs(limit: bool) void {
    if (!fix) return;
    d3d.setf(arg(2), pacer.easeDiv(d3d.memf(arg(2)), step));
    if (limit) scale(arg(3), step);
}

/// Turn to an angle (ptr, speed*, target, acceleration, top speed), speeds a tick.
extern fn sub_00068660_gen() void;
export fn sub_00068660() void {
    steerArgs();
    sub_00068660_gen();
}
/// Move to a position, the same way.
extern fn sub_00068910_gen() void;
export fn sub_00068910() void {
    steerArgs();
    sub_00068910_gen();
}
fn steerArgs() void {
    if (!fix) return;
    scale(arg(3), step * step);
    scale(arg(4), step);
}

// ── Enemies ─────────────────────────────────────────────────────────────────
// In the object: +0xB0 how hard the player pushes it, +0xD0 its age in whole ticks,
// +0xF4 how far it falls a tick, +0x114 flags, +0x158 progress along its path.
// Its type's table: +0x264, +0x268 acceleration and top speed.

/// One enemy's thinking (enemy). Its age counts on the beat, so it stays in 1/30 s: effects
/// and sight checks run at `age % n == 0`.
extern fn sub_00047FE0_gen() void;
export fn sub_00047FE0() void {
    const age = d3d.mem32(arg(0)) + 0xD0;
    const was = d3d.mem32(age);
    sub_00047FE0_gen();
    if (fix and !beat and d3d.mem32(age) == was +% 1) std.mem.writeInt(u32, d3d.ptr(age)[0..4], was, .little);
}

/// An enemy's effects at `age % n == 0`: once for each age.
extern fn sub_000463F0_gen() void;
export fn sub_000463F0() void {
    if (off()) return;
    sub_000463F0_gen();
}

/// Move an enemy against the world (enemy). It falls by +0xF4, which then grows by 20 a
/// tick up to 1000 (on the ground it is 20 every tick); over 200 sets a flag. It moves in
/// whole steps of 300 (0x175BA8), rounded up: a charge of 315 a tick really covers 600.
extern fn sub_0006CAC0_gen() void;
export fn sub_0006CAC0() void {
    if (!fix) return sub_0006CAC0_gen();
    const e = d3d.mem32(arg(0));
    const fall = d3d.memf(e + 0xF4);
    d3d.setf(e + 0xF4, fall * step);
    d3d.setf(0x175BA8, 300 * step);
    sub_0006CAC0_gen();
    d3d.setf(0x175BA8, 300);
    if (d3d.memf(e + 0xF4) != @min(fall * step + 20, 1000)) return; // the ground's
    const next = @min(fall + 20 * step, 1000);
    d3d.setf(e + 0xF4, next);
    if (next > 200) std.mem.writeInt(u32, d3d.ptr(e + 0x114)[0..4], d3d.mem32(e + 0x114) | 0x200000, .little);
}

/// How far did the platform move this tick (out, platform)? Whoever stands on it moves as
/// far. The stage scripts move platforms on the beat, so not at all in between.
extern fn sub_00028000_gen() void;
export fn sub_00028000() void {
    const out = d3d.mem32(arg(0));
    sub_00028000_gen();
    if (fix and !beat) @memset(d3d.ptr(out)[0..12], 0);
}

/// A leap to a point (enemy): step 0 of it (+0x170) sets the speed (+0x164) to a 90th of
/// the way, which it then moves every tick.
extern fn sub_00052560_gen() void;
export fn sub_00052560() void {
    const e = d3d.mem32(arg(0));
    const aims = d3d.mem32(e + 0x170) == 0;
    sub_00052560_gen();
    if (fix and aims) for (0..3) |i| scale(e + 0x164 + @as(u32, @intCast(i)) * 4, step);
}

/// Steps of attacks (enemy) that move the enemy (+0x1F0) by a fixed way a tick: leaps,
/// lunges, sinking into the ground.
extern fn sub_000479A0_gen() void;
export fn sub_000479A0() void {
    ownMove(&sub_000479A0_gen);
}
extern fn sub_0004D150_gen() void;
export fn sub_0004D150() void {
    ownMove(&sub_0004D150_gen);
}
extern fn sub_0004D330_gen() void;
export fn sub_0004D330() void {
    ownMove(&sub_0004D330_gen);
}
extern fn sub_0005DAD0_gen() void;
export fn sub_0005DAD0() void {
    ownMove(&sub_0005DAD0_gen);
}
extern fn sub_000612A0_gen() void;
export fn sub_000612A0() void {
    ownMove(&sub_000612A0_gen);
}
extern fn sub_00061550_gen() void;
export fn sub_00061550() void {
    ownMove(&sub_00061550_gen);
}
extern fn sub_00063230_gen() void;
export fn sub_00063230() void {
    ownMove(&sub_00063230_gen);
}
extern fn sub_00064DD0_gen() void;
export fn sub_00064DD0() void {
    ownMove(&sub_00064DD0_gen);
}
fn ownMove(f: *const fn () callconv(.c) void) void {
    if (!fix) return f();
    const at = d3d.mem32(arg(0)) + 0x1F0;
    const was = [3]f32{ d3d.memf(at), d3d.memf(at + 4), d3d.memf(at + 8) };
    f();
    for (was, 0..) |v, i| {
        const now = at + @as(u32, @intCast(i)) * 4;
        d3d.setf(now, v + (d3d.memf(now) - v) * step);
    }
}

/// Fly on along a curve (enemy, in eax) by +0x168.
extern fn sub_0004FFF0_gen() void;
export fn sub_0004FFF0() void {
    const speed = g_eax + 0x168;
    const was = d3d.memf(speed);
    if (fix) scale(speed, step);
    sub_0004FFF0_gen();
    if (fix) d3d.setf(speed, was);
}

/// A glow that swells and fades, 0.05 radians a tick.
extern fn sub_0004C5A0_gen() void;
export fn sub_0004C5A0() void {
    if (fix) slower(0x13C0BD8, 0.05);
    sub_0004C5A0_gen();
}

/// The player pushes an enemy (enemy); the push fades by 0.02 a tick.
extern fn sub_00045ED0_gen() void;
export fn sub_00045ED0() void {
    const push = d3d.mem32(arg(0)) + 0xB0;
    if (fix and d3d.memf(push) > 0) slower(push, -0.02);
    sub_00045ED0_gen();
}

/// These read the table's speeds themselves, not through the helpers.
extern fn sub_0005A310_gen() void;
export fn sub_0005A310() void {
    ownSpeed(&sub_0005A310_gen, step * step);
}
extern fn sub_0005A450_gen() void;
export fn sub_0005A450() void {
    ownSpeed(&sub_0005A450_gen, step * step);
}
extern fn sub_0005D300_gen() void;
export fn sub_0005D300() void {
    ownSpeed(&sub_0005D300_gen, step); // +0x264 is a speed here
}
extern fn sub_00065170_gen() void;
export fn sub_00065170() void {
    ownSpeed(&sub_00065170_gen, step);
}
fn ownSpeed(f: *const fn () callconv(.c) void, first: f32) void {
    if (!fix) return f();
    const table = d3d.mem32(d3d.mem32(d3d.mem32(arg(0))) + 4);
    const was = [2]f32{ d3d.memf(table + 0x264), d3d.memf(table + 0x268) };
    d3d.setf(table + 0x264, was[0] * first);
    d3d.setf(table + 0x268, was[1] * step);
    f();
    d3d.setf(table + 0x264, was[0]);
    d3d.setf(table + 0x268, was[1]);
}

/// An enemy along its path (enemy): 0.02 of it a tick.
extern fn sub_0005A240_gen() void;
export fn sub_0005A240() void {
    if (fix) slower(d3d.mem32(arg(0)) + 0x158, 0.02);
    sub_0005A240_gen();
}

// ── Whole systems at 30 a second ────────────────────────────────────────────
// They count whole ticks throughout, and none of them draws. On the beat they run with the
// game's own step, so they do what they always did; what they move is as smooth as before.

/// Not this tick: return at once (cdecl).
fn off() bool {
    if (!fix or beat) return false;
    g_esp += 4;
    return true;
}
fn onBeat(f: *const fn () callconv(.c) void) void {
    if (off()) return;
    if (fix) d3d.setf(STEP, 1);
    f();
    if (fix) d3d.setf(STEP, step);
}

/// The stage's own script (table 0x1C74D8, by stage).
extern fn sub_00026BF0_gen() void;
export fn sub_00026BF0() void {
    onBeat(&sub_00026BF0_gen);
}
/// Effects: emitters, particles, trails (table 0x1C9788, by kind).
extern fn sub_00037070_gen() void;
export fn sub_00037070() void {
    onBeat(&sub_00037070_gen);
}
/// Scenery breaking and flying off.
extern fn sub_0002A5B0_gen() void;
export fn sub_0002A5B0() void {
    onBeat(&sub_0002A5B0_gen);
}
/// Lights fading out.
extern fn sub_0001E920_gen() void;
export fn sub_0001E920() void {
    onBeat(&sub_0001E920_gen);
}
/// The waves of the lake in Lair of Fire.
extern fn sub_00035470_gen() void;
export fn sub_00035470() void {
    onBeat(&sub_00035470_gen);
}
/// Slow motion: which ticks the world stands still.
extern fn sub_00011330_gen() void;
export fn sub_00011330() void {
    onBeat(&sub_00011330_gen);
}
/// The motes around the HUD's gauges (called as they are drawn).
extern fn sub_00018710_gen() void;
export fn sub_00018710() void {
    onBeat(&sub_00018710_gen);
}

// ── Single values ───────────────────────────────────────────────────────────

/// What comes adds `by` a tick to this: take the surplus off first.
fn slower(at: u32, by: f32) void {
    d3d.setf(at, d3d.memf(at) - by * (1 - step));
}

/// Advance a model's animation (node, frames, loop). One caller passes a fixed 1.
extern fn sub_00021750_gen() void;
export fn sub_00021750() void {
    if (fix and d3d.mem32(g_esp) == 0x1DA14) scale(arg(1), step);
    sub_00021750_gen();
}

/// Scroll a material's four texture layers (material, 8 speeds): scaled copies on the stack.
extern fn sub_00024340_gen() void;
export fn sub_00024340() void {
    if (!fix) return sub_00024340_gen();
    const esp = g_esp;
    const speeds = d3d.mem32(arg(1));
    const copy = esp - 32;
    for (0..8) |i| d3d.setf(copy + @as(u32, @intCast(i)) * 4, d3d.memf(speeds + @as(u32, @intCast(i)) * 4) * step);
    const frame = [3]u32{ d3d.mem32(esp), d3d.mem32(arg(0)), copy };
    g_esp = copy - 12;
    for (frame, 0..) |v, i| std.mem.writeInt(u32, d3d.ptr(g_esp + @as(u32, @intCast(i)) * 4)[0..4], v, .little);
    sub_00024340_gen();
    g_esp = esp + 4;
}

/// Blend to a new area's light over 30 ticks (light, area): the clock at +0x390.
extern fn sub_0001EDB0_gen() void;
export fn sub_0001EDB0() void {
    const l = d3d.mem32(arg(0));
    if (fix and d3d.memf(l + 0x394) > 0) slower(l + 0x390, 1);
    sub_0001EDB0_gen();
}

/// The player's hair and what they carry (this); the swing is 0.05 radians a tick. To the
/// stage's wind it adds a push (+0xD30) that the stage's script sets on the beat, and clears
/// it: the ticks between take the last one. In Lair of Fire it is what keeps the hair down.
extern fn sub_00092D90_gen() void;
export fn sub_00092D90() void {
    const last = struct {
        var push: [12]u8 = @splat(0);
    };
    const push = d3d.ptr(g_ecx + 0xD30)[0..12];
    if (fix) {
        if (beat) last.push = push.* else push.* = last.push;
        slower(0x13D9964, 0.05);
    }
    sub_00092D90_gen();
}

/// Cloth (this): +0x27C small steps for each 1/30 s, cut to a whole number a tick. Those
/// cut off (1 of 1.67 at 72) come in a later tick.
extern fn sub_00096180_gen() void;
export fn sub_00096180() void {
    if (!fix) return sub_00096180_gen();
    const n: f64 = @floatFromInt(@max(1, d3d.mem32(g_ecx + 0x27C)));
    const due = pacer.wholeSteps(n, from, step);
    d3d.setf(STEP, @floatCast((due + 0.01) / n));
    sub_00096180_gen();
    d3d.setf(STEP, step);
}

/// The camera, shaking: its time left and two phases, each with its speed.
extern fn sub_00086360_gen() void;
export fn sub_00086360() void {
    if (fix and d3d.memf(0x13D8CFC) > 0) {
        slower(0x13D8CFC, -1);
        slower(0x13D8D0C, d3d.memf(0x13D8D10));
        slower(0x13D8D00, d3d.memf(0x13D8D04));
    }
    sub_00086360_gen();
}

/// The camera follows the ground's height by a tenth of the way a tick (player, +0xA988),
/// and takes ten ticks from one zone's settings to the next (+0xA980 to 1 by +0xA984).
extern fn sub_00086400_gen() void;
export fn sub_00086400() void {
    const at = d3d.mem32(arg(0)) + 0xA988;
    const was = d3d.memf(at);
    if (fix) slower(at - 8, d3d.memf(at - 4));
    sub_00086400_gen();
    if (fix) d3d.setf(at, was + (d3d.memf(at) - was) * 10 / pacer.easeDiv(10, step));
}

/// The camera moves (this). Its position and what it looks at each go a share of the way
/// a tick (+0x90, +0xC0), at least +0x9C, +0xCC and at most +0xA8, +0xD8; the zone fills
/// these in before every call. Its turn away from walls (+0x3138 one way, +0x313C the
/// other) grows with how near they are and halves, every tick: a part of that change
/// leaves the angle it settles at alone.
extern fn sub_0007C5D0_gen() void;
export fn sub_0007C5D0() void {
    if (!fix) return sub_0007C5D0_gen();
    const fields = g_ecx + 0x90;
    const size = 0xE4 - 0x90;
    const was = d3d.ptr(fields)[0..size].*;
    for ([_]u32{ 0x00, 0x30 }) |part| for (0..3) |axis| {
        const at = fields + part + @as(u32, @intCast(axis)) * 4;
        easeShare(at);
        scale(at + 0x0C, step);
        scale(at + 0x18, step);
    };
    const walls = g_ecx + 0x3138;
    const old = [2]f32{ d3d.memf(walls), d3d.memf(walls + 4) };
    sub_0007C5D0_gen();
    for (old, 0..) |v, i| {
        const at = walls + @as(u32, @intCast(i)) * 4;
        d3d.setf(at, v + (d3d.memf(at) - v) * 2 / pacer.easeDiv(2, step));
    }
    d3d.ptr(fields)[0..size].* = was;
}
fn easeShare(at: u32) void {
    const share = d3d.memf(at);
    if (share > 0) d3d.setf(at, 1 / pacer.easeDiv(1 / share, step));
}

/// Was a button pressed `from` to `to` ticks ago (this, from, to, mask)? The jump's buffer.
extern fn sub_0008A0B0_gen() void;
export fn sub_0008A0B0() void {
    if (fix) for (0..2) |i| {
        const ago: f32 = @floatFromInt(d3d.mem32(arg(@intCast(i))));
        std.mem.writeInt(u32, d3d.ptr(arg(@intCast(i)))[0..4], @intFromFloat(@min(@round(ago / step), 255)), .little);
    };
    sub_0008A0B0_gen();
}

// ── The rest ────────────────────────────────────────────────────────────────

/// Weather and other particles kept apart from 0x37070's.
extern fn sub_000D5370_gen() void;
export fn sub_000D5370() void {
    onBeat(&sub_000D5370_gen);
}
/// The water's surface.
extern fn sub_000DB930_gen() void;
export fn sub_000DB930() void {
    onBeat(&sub_000DB930_gen);
}
/// Three colours of the HUD that pulse by a count of ticks.
extern fn sub_00018480_gen() void;
export fn sub_00018480() void {
    if (off()) return;
    sub_00018480_gen();
}

/// The pads' read (0x2FB90, hooked in manual.zig) also plays the rumble, one entry of its two
/// patterns each time: which entries (0x1120FA0, 0x1120FAC) and which patterns (0x1120FA8,
/// 0x1120FB4), cleared at their ends. Some menus read every second tick, so what counts is a
/// beat since the last read, not one now.
pub fn readPads(f: *const fn () callconv(.c) void) void {
    const seen = struct {
        var beats: u32 = 0;
    };
    const rumble = d3d.ptr(0x1120FA0)[0..0x18];
    const was = rumble.*;
    f();
    if (fix and beats == seen.beats) rumble.* = was;
    seen.beats = beats;
}

/// Two parts of a carried weapon's glow come up by 0.05 a tick (this one: +0x59C, +0x6BC).
extern fn sub_0001D8F0_gen() void;
export fn sub_0001D8F0() void {
    const o = d3d.mem32(arg(0));
    if (fix and o != 0 and d3d.mem32(0x20D190) != 0) for ([_]u32{ 0x59C, 0x6BC }) |at| {
        if (d3d.memf(o + at) < 1) slower(o + at, 0.05);
    };
    sub_0001D8F0_gen();
}
