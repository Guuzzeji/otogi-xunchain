//! Hand-written overrides and the runtime hooks the lifted code calls.
//! Port of xboxrecomp/templates/new-game/src/recomp_manual.c.
const std = @import("std");

const RecompFn = *const fn () callconv(.c) void;

extern var g_icall_trace: [16]u32;
extern var g_icall_trace_idx: u32;
extern var g_icall_count: u64;

extern threadlocal var g_eax: u32;
extern threadlocal var g_ecx: u32;
extern threadlocal var g_edx: u32;
extern threadlocal var g_esp: u32;
extern var g_xbox_mem_offset: isize;

fn guest(comptime T: type, va: u32) *volatile T {
    return @ptrFromInt(@as(usize, @bitCast(g_xbox_mem_offset)) + va);
}

fn mem32(va: u32) *volatile u32 {
    return @ptrFromInt(@as(usize, @bitCast(g_xbox_mem_offset)) + va);
}

const D3D_DEVICE_PTR: u32 = 0x1051C8; // XDK 5455 D3D's global device pointer

/// Extra indirect-call targets. The overrides below are listed in
/// seeds/manual.h, so the lifter leaves their bodies out and the dispatch
/// table already points at these exports.
export fn recomp_lookup_manual(va: u32) ?RecompFn {
    _ = va;
    return null;
}

/// XAPI DVD media check. Its cert flag (cert+0x1D8 bit 0) asks for the disc's
/// security sector via READ DVD STRUCTURE, which a plain ISO does not carry, so
/// it fails five times and the title reboots to the dashboard. Report success
/// (STATUS_SUCCESS), as an authenticated drive would.
export fn sub_000E571D() void {
    g_eax = 0;
    g_esp += 4; // ret
}

/// D3D BlockOnTime(fence, flags): spins until the GPU semaphore (*(device+0x30))
/// reaches the fence. Nothing executes the pushbuffer, so nothing ever writes the
/// semaphore. Point it at the device's own fence counter (device+0x2C) instead:
/// every fence then reads as done, for this wait and for every other semaphore
/// reader (ring make-space). With that pointer the original body returns at once.
/// Re-applied on each call because a device reset rewrites the field.
/// ponytail: GPU "always caught up"; M3's renderer needs a real semaphore if a
/// pushbuffer executor runs behind the title (xboxrecomp d3d8ltcg-device-context.md).
export fn sub_000FA2A0() void {
    const dev = mem32(D3D_DEVICE_PTR).*;
    mem32(dev + 0x30).* = dev + 0x2C;
    g_eax = mem32(dev + 0x2C).*;
    g_esp += 12; // ret 8
}

/// D3D pushbuffer kick (ecx = device). The original sets the PFB flush bit and
/// spins until the GPU clears it, then writes PUT. Here the nv2a-ack thread
/// clears it once per millisecond, and the ring fills several times a frame:
/// 17% of the guest thread in a 2,400-draw scene. Nothing executes the
/// pushbuffer, so write PUT and return, leaving the registers as the original
/// does. The recording (0x2000) and wait-for-idle paths keep the original body.
extern fn sub_000FA0C0_gen() void;
export fn sub_000FA0C0() void {
    const dev = g_ecx;
    const flags = mem32(dev + 8).*;
    if (flags & 0x2000 != 0 or mem32(0x104D20).* != 0) return sub_000FA0C0_gen();
    g_edx = mem32(if (flags & 4 != 0) dev + 0x358 else dev).* & 0x0FFFFFFF;
    g_ecx = mem32(dev + 0x1800).*;
    mem32(g_ecx + 0x40).* = g_edx;
    g_eax = 0;
    g_esp += 4; // ret
}

/// RECOMP_ICALL could not resolve a target.
export fn recomp_icall_fail_log(va: u32) void {
    std.debug.print("[ICALL] Failed to resolve VA 0x{X:0>8} (total calls: {d})\n  Recent ICALL targets:\n", .{ va, g_icall_count });
    for (0..16) |i| {
        const t = g_icall_trace[(g_icall_trace_idx -% 16 +% @as(u32, @intCast(i))) & 15];
        if (t != 0) std.debug.print("    [{d:>2}] 0x{X:0>8}\n", .{ i, t });
    }
}

var not_code_seen: [16]u32 = undefined;
var not_code_hits: [16]u64 = undefined;
var not_code_count: usize = 0;

/// An indirect call to a non-code address. Logged at hit 1, 10, 100, ... per address
/// so a spin shows up as a progression instead of millions of lines.
export fn recomp_icall_not_code_log(va: u32) void {
    const i = std.mem.indexOfScalar(u32, not_code_seen[0..not_code_count], va) orelse blk: {
        if (not_code_count == not_code_seen.len) return;
        not_code_seen[not_code_count] = va;
        not_code_hits[not_code_count] = 0;
        not_code_count += 1;
        break :blk not_code_count - 1;
    };
    not_code_hits[i] += 1;
    var n = not_code_hits[i];
    while (n >= 10 and n % 10 == 0) n /= 10;
    if (n != 1) return;
    std.debug.print("[ICALL] target 0x{X:0>8} is not code -- skipped {d} time(s) (null or wild function pointer, at call #{d})\n", .{ va, not_code_hits[i], g_icall_count });
}

var unimpl_printed: u32 = 0;

/// The lifter emits this at every instruction it could not translate (a no-op).
/// RECOMP_UNIMPL_TRAP=1 aborts at the first hit.
export fn recomp_unimpl(text: [*:0]const u8, va: u32) void {
    const trap = std.c.getenv("RECOMP_UNIMPL_TRAP");
    const stop = trap != null and trap.?[0] != 0 and trap.?[0] != '0';
    if (unimpl_printed < 50 or stop) {
        unimpl_printed += 1;
        std.debug.print("[UNIMPL] untranslated instruction REACHED: `{s}` at 0x{X:0>8} (a no-op; set RECOMP_UNIMPL_TRAP=1 to stop here)\n", .{ text, va });
    }
    if (stop) std.process.abort();
}

/// Game's per-frame movie step (XMV): returns 1 once the movie has ended.
/// RECOMP_NO_MOVIE=1 reports every movie as ended at once.
extern fn sub_000C81A0_gen() void;
export fn sub_000C81A0() void {
    if (std.c.getenv("RECOMP_NO_MOVIE") == null) return sub_000C81A0_gen();
    g_eax = 1;
    g_esp += 4; // ret
}

/// D3DXMatrixPerspectiveFovLH(pOut, fovy, aspect, zn, zf). Widescreen is hor+:
/// the screen's 4:3 aspect widens to the back buffer's; other aspects stay.
/// The title screen's (called from 0xD09BF) stays 4:3: its 3D logo is part of
/// a 4:3 composition that copies the back buffer onto itself.
/// The same projections get settings.ini fov: times the game's field of view.
extern fn sub_000E983E_gen() void;
export fn sub_000E983E() void {
    const aspect: *volatile f32 = @ptrCast(mem32(g_esp + 12));
    if (@abs(aspect.* - 4.0 / 3.0) < 0.01 and mem32(g_esp).* != 0xD09BF) {
        const gl_hle = @import("gl_hle.zig");
        aspect.* *= gl_hle.wide();
        gl_hle.wide_frame = gl_hle.gframe;
        const fovy: *volatile f32 = @ptrCast(mem32(g_esp + 8));
        fovy.* = @min(fovy.* * @import("cheats.zig").envScale("RECOMP_FOV"), 2.6); // under 150 degrees
    }
    sub_000E983E_gen();
}

/// The stage camera's cull planes: (fov, height / width, near, far, &eye), built
/// apart from the projection (issue #60). They get the same widening and fov as
/// sub_000E983E gives the picture, or objects at the sides of the view are culled.
extern fn sub_00016A80_gen() void;
export fn sub_00016A80() void {
    const ratio: *volatile f32 = @ptrCast(mem32(g_esp + 8));
    if (@abs(ratio.* - 3.0 / 4.0) < 0.01) {
        ratio.* /= @import("gl_hle.zig").wide();
        const fov: *volatile f32 = @ptrCast(mem32(g_esp + 4));
        fov.* = @min(fov.* * @import("cheats.zig").envScale("RECOMP_FOV"), 2.6);
        const asked = @import("harness.zig").cull_fov;
        if (asked != 0) fov.* = asked;
    }
    sub_00016A80_gen();
}

/// The game's pad read (pads, cdecl; the stage loop passes 0x1120FB8): XAPI
/// state to each port's 0xDC-byte record, sticks as floats at +20 (LX LY RX
/// RY) after its dead zone, XInput's sticks at +10. Camera speed and the mouse
/// act on port 0's right stick there, past the stick's full throw.
extern fn sub_00044060_gen() void;
export fn sub_00044060() void {
    const a = mem32(g_esp + 4).*;
    const base = if (a == 0) 0x1387108 else a;
    sub_00044060_gen();
    @import("input.zig").camera(guest([2]f32, base + 28), guest([2]i16, base + 14));
}

/// The game's sphere-against-frustum test (center*, radius) -> al, cdecl: near,
/// far (0x1E6994) and four side planes. Counted per call site for the debug
/// menu, which clears the counts each game frame.
pub const CullSite = struct { from: u32 = 0, tested: u32 = 0, visible: u32 = 0 };
pub var cull: [32]CullSite = @splat(.{});
extern fn sub_000167B0_gen() void;
export fn sub_000167B0() void {
    const from = mem32(g_esp).*;
    sub_000167B0_gen();
    for (&cull) |*c| {
        if (c.from == 0) c.from = from;
        if (c.from != from) continue;
        c.tested += 1;
        c.visible += g_eax & 1;
        return;
    }
}

/// XMVDecoder_GetNextFrame(decoder, surface, *status, *time), stdcall. The trailer asks again
/// and again until the next picture is due (status 0: not yet); under a test that is a millisecond on.
extern fn sub_001466A8_gen() void;
export fn sub_001466A8() void {
    const harness = @import("harness.zig");
    const status = arg(3);
    sub_001466A8_gen();
    if (harness.stepped and mem32(status).* == 0) harness.spin();
}

/// XAPI Sleep(ms), stdcall. The sound streamer (0x72DA0, the game's only other
/// thread) sleeps 33 ms between passes; under a test it waits for the next tick.
extern fn sub_000E2BB0_gen() void;
export fn sub_000E2BB0() void {
    const harness = @import("harness.zig");
    if (!harness.stepped) return sub_000E2BB0_gen();
    switch (mem32(g_esp).*) {
        0x72E2C => harness.soundWait(),
        0xC82C6, 0x1463F5 => harness.spin(), // the trailer: its first picture, its end
        else => return sub_000E2BB0_gen(),
    }
    ret(0, 4);
}

/// Whether the sound thread has done what it was asked (this* in ecx) -> al. The
/// menu polls it in a loop within one tick, so under a test each no is a pass.
extern fn sub_00072E60_gen() void;
export fn sub_00072E60() void {
    const harness = @import("harness.zig");
    sub_00072E60_gen();
    if (harness.stepped and g_eax == 0) harness.spin();
}

/// Stop a stream (this* in ecx): command 3 at +0x1EC, then spins until the sound
/// thread took it (0) and the state at +0x1E8 is 5. Under a test that thread
/// waits for the game's, so run its passes here.
extern fn sub_00072A50_gen() void;
export fn sub_00072A50() void {
    const harness = @import("harness.zig");
    const s = g_ecx;
    if (!harness.stepped or mem32(s + 0x250).* == 0) return sub_00072A50_gen();
    mem32(s + 0x1EC).* = 3;
    while (mem32(s + 0x1E8).* != 5 or mem32(s + 0x1EC).* != 0) harness.spin();
    ret(1, 0);
}

/// The loops that wait for the sound chip within a tick: the sound thread's, for a
/// stream's voice to stop; the game's three, for a sound effect's; DirectSound's,
/// for a voice it frees to go idle.
/// Under a test the chip's clock stands still then, so each poll moves it.
extern fn sub_000728C0_gen() void;
export fn sub_000728C0() void {
    if (mem32(g_esp).* == 0x731DA) @import("harness.zig").chipPoll();
    sub_000728C0_gen();
}
extern fn sub_0006EDF0_gen() void;
export fn sub_0006EDF0() void {
    switch (mem32(g_esp).*) {
        0x6EECE, 0x6EF27, 0x6EF6C => @import("harness.zig").chipPoll(),
        else => {},
    }
    // 0x6EF50 stops a sound, then loops on this until bit 0 (playing) clears. A player's log, with
    // the game's logic at 60, shows that loop never ending: after a second, say it stopped.
    // ponytail: bounds the freeze; why DirectSound never reported the stop is unexplained.
    const stopping = !@import("harness.zig").stepped and mem32(g_esp).* == 0x6EF6C;
    sub_0006EDF0_gen();
    if (!stopping) return;
    const wait = struct {
        threadlocal var since: f64 = 0;
    };
    const now = @import("host.zig").nowMs();
    if (wait.since == 0) wait.since = now;
    if (g_eax & 1 != 0) {
        if (now - wait.since < 1000) return;
        std.debug.print("[SND] a stopped sound still plays after a second: not waited for\n", .{});
        g_eax &= ~@as(u32, 1);
    }
    wait.since = 0;
}
extern fn sub_0012D13B_gen() void;
export fn sub_0012D13B() void {
    if (mem32(g_esp).* == 0x12DC1F) @import("harness.zig").chipPoll();
    sub_0012D13B_gen();
}

/// Read the pads. Leaving the pause menu, the game reads them in a loop (0xC87D0)
/// until the button is up, all within one tick: a test's pad lets go there.
extern fn sub_0002FB90_gen() void;
export fn sub_0002FB90() void {
    const harness = @import("harness.zig");
    if (harness.on and mem32(g_esp).* == 0xC87DA) harness.pad = @splat(0);
    @import("logic_rate.zig").readPads(&sub_0002FB90_gen);
}

// ── XAPI input (XPP section) ────────────────────────────────────────────────
// The title talks to its pad through XAPI's USB stack, which hangs and then
// crashes on the toolkit's OHCI model. Replace the eight entry points it calls
// with the toolkit's host input: usb_gamepad_report merges the host XInput pad,
// the keyboard and RECOMP_PAD_SCRIPT into an XID report, whose bytes 2..19 are
// exactly XINPUT_GAMEPAD. All are stdcall; args start at [esp+4].
// ponytail: port 0 only, always present (the keyboard stands in for a missing
// pad); report hot-plug and ports 1-3 if co-op is wanted.

extern fn usb_gamepad_report(pad: c_int, out: [*]u8, max: c_int) c_int;

fn arg(n: u32) u32 {
    return mem32(g_esp + 4 * n).*;
}

fn ret(eax: u32, arg_bytes: u32) void {
    g_eax = eax;
    g_esp += 4 + arg_bytes;
}

fn guestBytes(va: u32, len: usize) []u8 {
    const p: [*]u8 = @ptrFromInt(@as(usize, @bitCast(g_xbox_mem_offset)) + va);
    return p[0..len];
}

/// XInitDevices(count, types)
export fn sub_0016E924() void {
    ret(0, 8);
}

/// XGetDevices(type) -> bitmask of occupied ports
export fn sub_0016E929() void {
    ret(1, 4);
}

/// XGetDeviceChanges(type, *insertions, *removals) -> any change. The game
/// opens a pad on its insertion, so port 0 arrives once, as on hardware.
var pad_arrived = false;
export fn sub_0016E94B() void {
    mem32(arg(2)).* = if (pad_arrived) 0 else 1;
    mem32(arg(3)).* = 0;
    ret(if (pad_arrived) 0 else 1, 12);
    pad_arrived = true;
}

/// XInputOpen(type, port, slot, params) -> handle (port + 1), or 0
export fn sub_0016EA1A() void {
    ret(if (arg(2) == 0) 1 else 0, 16);
}

/// XInputClose(handle)
export fn sub_0016EA70() void {
    ret(0, 4);
}

/// XInputGetCapabilities(handle, *caps): XINPUT_CAPABILITIES is 26 bytes,
/// SubType at 0, In (an XINPUT_GAMEPAD of supported bits) at 4, Out at 22.
export fn sub_0016EA7C() void {
    const caps = guestBytes(arg(2), 26);
    @memset(caps, 0xFF);
    caps[0] = 1; // XINPUT_DEVSUBTYPE_GC_GAMEPAD
    caps[1] = 0;
    caps[2] = 0;
    caps[3] = 0;
    ret(0, 8);
}

var pad_last: [18]u8 = @splat(0);
var pad_packet: u32 = 0;

/// XInputGetState(handle, *state): dwPacketNumber, then XINPUT_GAMEPAD (18 bytes).
export fn sub_0016EC54() void {
    var report: [20]u8 = undefined;
    _ = usb_gamepad_report(@intCast(arg(1) -% 1), &report, report.len);
    const harness = @import("harness.zig");
    if (harness.on and !harness.keys) report[2..20].* = harness.pad;
    @import("pad.zig").hostPad(report[2..20]);
    if (!std.mem.eql(u8, &pad_last, report[2..20])) {
        pad_last = report[2..20].*;
        pad_packet +%= 1;
    }
    const state = guestBytes(arg(2), 22);
    std.mem.writeInt(u32, state[0..4], pad_packet, .little);
    @memcpy(state[4..22], &pad_last);
    ret(0, 8);
}

/// XInputSetState(handle, *feedback): rumble to the host pad. XINPUT_FEEDBACK
/// is a 66-byte header (dwStatus, hEvent, Reserved[58]), then the left and
/// right motor speeds. Completes at once: dwStatus 0, ERROR_IO_PENDING returned
/// as the XDK does on success.
/// ponytail: the header's hEvent is not signalled; Otogi polls dwStatus.
extern fn xbox_InputSetState(port: u32, vib: *const [2]u16) u32;
export fn sub_0016ECC7() void {
    const fb = arg(2);
    const r = guestBytes(fb + 66, 4);
    const motors = [2]u16{ std.mem.readInt(u16, r[0..2], .little), std.mem.readInt(u16, r[2..4], .little) };
    _ = xbox_InputSetState(arg(1) -% 1, &motors);
    mem32(fb).* = 0;
    ret(997, 8);
}
