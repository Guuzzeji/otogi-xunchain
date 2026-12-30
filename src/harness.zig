//! Test harness (tests/e2e): a script steps the game tick by tick. Off unless
//! RECOMP_HARNESS=<port>: the game then connects to that port on 127.0.0.1 (the
//! script listens, so the game never opens a port) and, at the end of every
//! Swap, on the game thread, does what it is told until the next step.
//! The guest's clocks follow the tick count, not the PC's (g_xbox_virtual_ns).
//!
//! A request is op u8, a u32, b u32 (little endian), then its bytes:
//!   'S' step a ticks holding the 18-byte pad that follows -> a hashes (u64)
//!   'R' read b bytes at guest address a -> the bytes
//!   'W' write the b bytes that follow at a
//!   'H' hash b bytes at a after every tick, with the ranges before; a = b = 0 clears
//!   'P' -> a hash (u64) of each 4 KB page of guest RAM
//!   'N' seed the game thread's rand() with a
//!   'F' a = 1: do not wait for 30 Hz; 0: do
//! 'W', 'H', 'N' and 'F' answer one zero byte. The connection closing ends the game.
const std = @import("std");
const d3d = @import("d3d.zig");
const host = @import("host.zig");

const ram = 0x4000000;
const tick_ns = 1_000_000_000 / 30;
const Range = struct { at: u32, len: u32 };

pub var on = false;
pub var fast = false; // Swap does not wait for its 30 Hz slot
/// What the game's pad reads (XINPUT_GAMEPAD), as a host pad would give it.
pub var pad: [18]u8 = @splat(0);

var io: std.Io = undefined;
var stream: std.Io.net.Stream = undefined;
var rbuf: [4096]u8 = undefined;
var wbuf: [4096]u8 = undefined;
var reader: std.Io.net.Stream.Reader = undefined;
var writer: std.Io.net.Stream.Writer = undefined;
var ranges: [16]Range = undefined;
var range_n: usize = 0;
var left: u32 = 0; // ticks still to run before the next request

/// The toolkit's guest clocks read this when it is not 0 (kernel_hal.c).
extern var g_xbox_virtual_ns: u64;
extern var g_apu_state: ?*anyopaque;
extern fn mcpx_apu_catch_up(apu: *anyopaque) c_int;
extern fn xbox_HarnessTimers() void; // vblank, DPCs and kernel timers due by the clock
extern threadlocal var g_esp: u32;
extern threadlocal var g_eax: u32;
extern threadlocal var g_ecx: u32;
extern threadlocal var g_edx: u32;
extern fn sub_000EA0F2() void; // srand(seed), cdecl: the state is per thread

const KE_TICK_COUNT = 0x14D0020; // the kernel's millisecond count, which the game reads in place (KDATA_TICK_COUNT)

// The sound streamer runs one pass per tick while the game thread waits in tick().
const SOUND = 0x602E20; // its object; the vtable is set once it is made
var mtx: host.Lock = .{};
var sound_parked = false;
var sound_go = false;

/// The sound thread, in place of its Sleep between passes.
pub fn soundWait() void {
    mtx.lock();
    defer mtx.unlock();
    sound_parked = true;
    sound_esp = g_esp;
    sound_live = &g_esp;
    mtx.wakeAll();
    while (!sound_go) mtx.wait(100);
    sound_go = false;
    sound_parked = false;
}

/// One pass of the sound thread, while the game thread waits here.
fn soundPass() void {
    if (d3d.mem32(SOUND) == 0) return;
    mtx.lock();
    defer mtx.unlock();
    const t0 = host.nowMs();
    while (!sound_parked) { // its first pass
        if (host.nowMs() - t0 > 2000) return soundStuck();
        mtx.wait(10);
    }
    sound_go = true;
    mtx.wakeAll();
    while (sound_go or !sound_parked) {
        if (host.nowMs() - t0 > 2000) return soundStuck();
        mtx.wait(10);
    }
}

/// Before the kernel starts, so no clock is ever read from the PC.
pub fn start(the_io: std.Io) !void {
    const port = std.c.getenv("RECOMP_HARNESS") orelse return;
    io = the_io;
    const addr: std.Io.net.IpAddress = .{ .ip4 = .loopback(try std.fmt.parseInt(u16, std.mem.span(port), 10)) };
    stream = try addr.connect(io, .{ .mode = .stream });
    reader = .init(stream, io, &rbuf);
    writer = .init(stream, io, &wbuf);
    g_xbox_virtual_ns = 1_000_000_000;
    on = true;
    std.debug.print("[HARNESS] on, port {s}\n", .{port});
}

/// The end of a Swap (game thread).
pub fn tick() void {
    if (!on) return;
    chip(tick_ns / 2); // two halves: a vblank in each
    advance(tick_ns - tick_ns / 2);
    if (left != 0) {
        var h: std.hash.XxHash3 = .init(0);
        for (ranges[0..range_n]) |r| h.update(d3d.ptr(r.at)[0..r.len]);
        writer.interface.writeInt(u64, h.final(), .little) catch gone();
        left -= 1;
    }
    while (left == 0) serve() catch gone();
}

/// Where: the return addresses on its stack, innermost first.
fn soundStuck() void {
    const now = if (sound_live) |p| p.* else sound_esp;
    std.debug.print("[HARNESS] the sound thread is stuck:", .{});
    var at = now;
    while (at < sound_esp) : (at += 4) {
        const v = d3d.mem32(at);
        if (v > 0x11000 and v < 0x173000) std.debug.print(" {X}", .{v});
    }
    std.debug.print("\n", .{});
}
var sound_esp: u32 = 0; // the sound thread's, between passes
var sound_live: ?*volatile u32 = null; // and as it runs

/// Move the clock, then let what follows it catch up, one after the other: the
/// sound chip, then the sound thread.
fn advance(ns: u64) void {
    chip(ns);
    soundPass();
}

/// The game (either thread; they never run at once here) waits for the chip within
/// a tick: run it one EP period, 256 samples.
pub fn chipPoll() void {
    if (on and !in_chip) chip(5_334_000); // in_chip: asked from the chip's own interrupt
}
var in_chip = false;

fn chip(ns: u64) void {
    in_chip = true;
    defer in_chip = false;
    @atomicStore(u64, &g_xbox_virtual_ns, g_xbox_virtual_ns + ns, .seq_cst);
    std.mem.writeInt(u32, d3d.ptr(KE_TICK_COUNT)[0..4], @truncate(g_xbox_virtual_ns / 1_000_000), .little);
    if (g_apu_state) |apu| if (mcpx_apu_catch_up(apu) == 0) {
        late += 1;
        if (late <= 5) std.debug.print("[HARNESS] the sound chip did not catch up\n", .{});
    };
    xbox_HarnessTimers();
}
var late: u32 = 0;

/// The game waits for the sound thread inside a tick: a millisecond passes.
pub fn spin() void {
    advance(1_000_000);
}

fn gone() noreturn {
    std.debug.print("[HARNESS] connection closed\n", .{});
    std.process.exit(0);
}

fn serve() !void {
    const w = &writer.interface;
    const r = &reader.interface;
    try w.flush();
    const op = try r.takeByte();
    const a = try r.takeInt(u32, .little);
    const b = try r.takeInt(u32, .little);
    if (op == 'R' or op == 'W' or op == 'H') if (a > ram or b > ram - a) return error.BadRange;
    switch (op) {
        'S' => {
            try r.readSliceAll(&pad);
            left = a;
            return;
        },
        'R' => return w.writeAll(d3d.ptr(a)[0..b]),
        'P' => {
            for (0..ram / 4096) |i| try w.writeInt(u64, std.hash.XxHash3.hash(0, d3d.ptr(@intCast(i * 4096))[0..4096]), .little);
            return;
        },
        'W' => try r.readSliceAll(d3d.ptr(a)[0..b]),
        'H' => if (b == 0) {
            range_n = 0;
        } else {
            if (range_n == ranges.len) return error.TooManyRanges;
            ranges[range_n] = .{ .at = a, .len = b };
            range_n += 1;
        },
        'N' => srand(a),
        'F' => fast = a != 0,
        else => return error.BadRequest,
    }
    try w.writeByte(0);
}

fn srand(seed: u32) void {
    const regs = .{ g_esp, g_eax, g_ecx, g_edx };
    g_esp -= 8;
    std.mem.writeInt(u32, d3d.ptr(g_esp + 4)[0..4], seed, .little);
    std.mem.writeInt(u32, d3d.ptr(g_esp)[0..4], 0, .little); // the return address; the lifted ret only pops it
    sub_000EA0F2();
    g_esp, g_eax, g_ecx, g_edx = regs;
}
