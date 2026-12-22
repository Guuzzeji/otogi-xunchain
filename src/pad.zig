//! Host pad to Otogi pad (XInputGetState in manual.zig).
const std = @import("std");

/// A modern pad on Otogi's controls (XINPUT_GAMEPAD: buttons, 8 analog
/// buttons A B X Y Black White LT RT, then LX LY RX RY).
/// - LB/RB press LT/RT too. The host maps them to Black/White, which Otogi
///   does not use; its lock-on and dash are the triggers (Controller Config).
/// - The right stick turns the view the modern way: Otogi orbits the camera
///   (right turns the view left, up looks down) and has no option for it.
///   RECOMP_CAM_INVERT=0 keeps the original. RECOMP_CAM_INVERT_Y=1 then flips
///   up/down once more (inverted look, issue #17).
/// - The game ignores the inner 40% of each axis (0x44060: (|v| - 0.4) / 0.6),
///   a Duke-sized dead zone that makes the camera slow to respond on a modern
///   stick. Past a 15% host dead zone the right stick starts at the game's 40%.
pub fn hostPad(g: *[18]u8) void {
    g[8] = @max(g[8], g[6]);
    g[9] = @max(g[9], g[7]);
    for ([_]usize{ 14, 16 }) |o| {
        const raw: f32 = @floatFromInt(std.mem.readInt(i16, g[o..][0..2], .little));
        var v = raw / 32767;
        const m = @abs(v);
        v = if (m < 0.15) 0 else std.math.sign(v) * @min(0.4 + 0.6 * (m - 0.15) / 0.85, 1);
        v *= camSign(o == 16);
        std.mem.writeInt(i16, g[o..][0..2], @intFromFloat(v * 32767), .little);
    }
}

/// -1 where the camera settings flip a push on the right stick (x or y).
pub fn camSign(y: bool) f32 {
    const invert = if (std.c.getenv("RECOMP_CAM_INVERT")) |e| e[0] != '0' else true;
    const invert_y = if (std.c.getenv("RECOMP_CAM_INVERT_Y")) |e| e[0] != '0' else false;
    return if (invert != (y and invert_y)) -1 else 1;
}

test hostPad {
    var g: [18]u8 = @splat(0);
    g[6] = 255; // Black (LB)
    std.mem.writeInt(i16, g[14..16], 32767, .little); // RX full right
    std.mem.writeInt(i16, g[16..18], 1000, .little); // RY inside the host dead zone
    hostPad(&g);
    try std.testing.expectEqual(255, g[8]); // LT
    try std.testing.expectEqual(-32767, std.mem.readInt(i16, g[14..16], .little));
    try std.testing.expectEqual(0, std.mem.readInt(i16, g[16..18], .little));
    std.mem.writeInt(i16, g[14..16], -32768, .little);
    std.mem.writeInt(i16, g[16..18], 0x2000, .little); // 25%: just past the game's dead zone after mapping
    hostPad(&g);
    try std.testing.expectEqual(32767, std.mem.readInt(i16, g[14..16], .little));
    try std.testing.expect(std.mem.readInt(i16, g[16..18], .little) < -13107); // past the game's 40%
}

/// XINPUT_GAMEPAD as the toolkit's XBOX_GAMEPAD lays it out.
pub const Pad = extern struct {
    buttons: u16 = 0,
    analog: [8]u8 = @splat(0), // A B X Y Black White LT RT
    axes: [4]i16 = @splat(0), // LX LY RX RY
};

/// Every host pad plays the one guest pad: a button held on any is held, and
/// an axis is the one pushed furthest. So it does not matter which pad a
/// player picks up, nor that a pad and a virtual copy of it (DS4Windows,
/// Steam Input) both show up.
pub fn merge(into: *Pad, p: Pad) void {
    into.buttons |= p.buttons;
    for (&into.analog, p.analog) |*a, b| a.* = @max(a.*, b);
    for (&into.axes, p.axes) |*a, b| {
        if (@abs(b) > @abs(a.*)) a.* = b;
    }
}

test merge {
    var m: Pad = .{};
    merge(&m, .{ .buttons = 0x10, .analog = .{ 255, 0, 0, 0, 0, 0, 0, 0 }, .axes = .{ 100, 0, 0, -32768 } });
    merge(&m, .{ .buttons = 0x01, .analog = .{ 10, 0, 0, 0, 0, 0, 0, 90 }, .axes = .{ -20000, 0, 0, 5 } }); // the same pad again, or a second one
    try std.testing.expectEqual(0x11, m.buttons);
    try std.testing.expectEqual(255, m.analog[0]);
    try std.testing.expectEqual(90, m.analog[7]);
    try std.testing.expectEqual(-20000, m.axes[0]);
    try std.testing.expectEqual(-32768, m.axes[3]);
}

/// Slot i of `slots` is what plays control i (analog 0..7, then the button
/// bits, as in Pad): p with each control taken from its slot (settings.ini
/// pad_*, logic.pad_slots). A trigger on a button is pressed past a quarter;
/// the sticks stay.
pub fn remap(p: Pad, slots: *const [16]u8) Pad {
    var out = p;
    out.buttons = 0;
    out.analog = @splat(0);
    const down = slotsDown(p);
    for (slots, 0..) |s, c| {
        const v: u8 = if (s < 8) p.analog[s] else if (down >> @intCast(s) & 1 != 0) 255 else 0;
        if (c < 8) out.analog[c] = v else if (v >= 64) out.buttons |= @as(u16, 1) << @intCast(c - 8);
    }
    return out;
}

/// The slots held, a bit each: for catching the next button.
pub fn slotsDown(p: Pad) u16 {
    var m: u16 = p.buttons & 0xFF;
    m <<= 8;
    for (p.analog, 0..) |a, i| m |= @as(u16, @intFromBool(a >= 64)) << @intCast(i);
    return m;
}

test remap {
    const same: [16]u8 = .{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 };
    const p: Pad = .{ .buttons = 0x11, .analog = .{ 255, 0, 0, 0, 0, 0, 200, 0 }, .axes = .{ 5, 0, 0, 0 } };
    try std.testing.expectEqual(p, remap(p, &same));
    // Start plays A, LT plays the d-pad down, B is played by Start.
    var s = same;
    s[12] = 0; // Start <- A
    s[9] = 6; // d-pad down <- LT
    s[1] = 12; // B <- Start
    const r = remap(p, &s);
    try std.testing.expectEqual(0x13, r.buttons & 0xFF);
    try std.testing.expectEqual(255, r.analog[1]);
    try std.testing.expectEqual(255, r.analog[0]);
    try std.testing.expectEqual(5, r.axes[0]);
    try std.testing.expectEqual(0x0100 | 0x0040 | 0x1000, slotsDown(p) & 0x1140);
}
