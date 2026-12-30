//! Test harness (tests/e2e): a script steps the game tick by tick. Off unless
//! RECOMP_HARNESS=<port>: the game then connects to that port on 127.0.0.1 (the
//! script listens, so the game never opens a port) and, at the end of every
//! Swap, on the game thread, does what it is told until the next step.
//! The guest's clocks follow the tick count, not the PC's (g_xbox_virtual_ns), unless
//! RECOMP_HARNESS_REAL=1: then clocks, threads and locks are as a player has them, and no two
//! runs are quite the same. For what only goes wrong in real time.
//!
//! A request is op u8, a u32, b u32 (little endian), then its bytes:
//!   'S' step a ticks holding the 18-byte pad that follows -> a hashes (u64)
//!   'R' read b bytes at guest address a -> the bytes
//!   'W' write the b bytes that follow at a
//!   'H' hash b bytes at a after every tick, with the ranges before; a = b = 0 clears
//!   'P' -> a hash (u64) of each 4 KB page of guest RAM
//!   'N' seed the game thread's rand() with a
//!   'F' a tick lasts a microseconds: 33333 is the game's speed, more is slow motion,
//!       0 (the start) as fast as it runs. Only the wait changes, never the game
//!   'T' a ticks a second from now on (settings.ini logic_fps)
//!   'C' write a pictures of every tick from now on (0: none), logs/shot_<tick>_<i>of<a>.bmp:
//!       the last is the tick's own, the ones before it blended from the tick before.
//!       Answers once all the ticks so far are drawn and written
//!   'E' -> u32, u32: the address Swap was called from, the game's stack pointer after it
//!   'K' key a (an SDL scancode) goes down (b = 1) or up (0), as from the keyboard: the
//!       menus of our own (F1, F10) read it, and the game through its bindings until the
//!       next pad button
//!   'Y' a mouse click at a, b in the window
//!   'G' the 18-byte pad that follows, as from a plugged-in pad: only for our menus
//!   'U' -> u32 length, text: what our menus show (ui.cpp ui_dump); a = 1 also writes logs/menu.bmp
//!   'L' the window loses (a = 0) or gets (1) the keyboard focus
//!       These five also work while F10 holds the game; 'S' then waits for ever.
//!   'V' a: the game's test of what is in view takes the view for a / 1000 radians high (0: as always)
//!   'D' the next in-between picture takes a milliseconds longer to draw, as when a shader compiles
//!   'M' -> the last drawn frame's cost: f32 game ms, f32 render ms, u32 draws, u32 uploads,
//!       u32 frames shown so far, the in-between ones too
//! 'W', 'H', 'N', 'F', 'T', 'C', 'V', 'D', 'K', 'Y', 'L' and 'G' answer one zero byte. The connection closing ends the game.
const std = @import("std");
const d3d = @import("d3d.zig");
const host = @import("host.zig");
const gl_hle = @import("gl_hle.zig");
const logic_rate = @import("logic_rate.zig");
const sdl = @import("sdl");

const ram = 0x4000000;
const Range = struct { at: u32, len: u32 };

pub var on = false;
pub var stepped = false; // on, and the clock is the tick count
pub var period_ms: f64 = 0; // a tick's length on the PC's clock
pub var swap_from: u32 = 0; // which menu or loop drew the frame
pub var shots: u32 = 0; // pictures to write of each tick
pub var cull_fov: f32 = 0; // 'V': not 0: the height, in radians, of what the game takes for the view
pub var slow_pass: u32 = 0; // 'D': milliseconds
pub var no_pictures = false; // RECOMP_HARNESS_BLIND=1: no window, nothing drawn
/// What the game's pad reads (XINPUT_GAMEPAD), as a host pad would give it.
pub var pad: [18]u8 = @splat(0);
/// The keyboard plays, not `pad`: since the last 'K'.
pub var keys = false;
/// What a plugged-in pad would read, for our own menus (input.poll); null: none is in.
pub var menu_pad: ?[18]u8 = null;
var held: [18]u8 = @splat(0); // what the last 'S' asked for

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
    while (!sound_go) {
        mtx.wait(100);
        gameStuck();
    }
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
    on = true;
    stepped = std.c.getenv("RECOMP_HARNESS_REAL") == null;
    if (stepped) {
        // The game's threads take turns here, so the lock that keeps DirectSound's apart has nothing
        // to do; and with it on the toolkit runs vblanks and timers on the PC's clock.
        host.setEnv("RECOMP_DISPATCH_GATE", "0");
        g_xbox_virtual_ns = 1_000_000_000;
    }
    no_pictures = std.c.getenv("RECOMP_HARNESS_BLIND") != null;
    std.debug.print("[HARNESS] on, port {s}\n", .{port});
}

/// The end of a Swap (game thread).
pub fn tick() void {
    if (!on) return;
    if (stepped) {
        const tick_ns: u64 = @intFromFloat(1e9 / logic_rate.hz);
        chip(tick_ns / 2); // two halves: a vblank in each
        chip(tick_ns - tick_ns / 2);
        if (logic_rate.beat) soundPass(); // it sleeps 33 ms between passes
    }
    if (left != 0) {
        var h: std.hash.XxHash3 = .init(0);
        for (ranges[0..range_n]) |r| h.update(d3d.ptr(r.at)[0..r.len]);
        writer.interface.writeInt(u64, h.final(), .little) catch gone();
        left -= 1;
    }
    @atomicStore(f64, &tick_at, 0, .monotonic);
    while (left == 0) serve() catch gone();
    game_esp = g_esp;
    game_live = &g_esp;
    @atomicStore(f64, &tick_at, host.nowMs(), .monotonic);
}

/// Where: the return addresses on its stack, innermost first.
fn soundStuck() void {
    stack("sound", if (sound_live) |p| p.* else sound_esp, sound_esp);
}

/// Asked by the sound thread while it waits: once if a tick takes over 5 s.
fn gameStuck() void {
    const t0 = @atomicLoad(f64, &tick_at, .monotonic);
    if (t0 == 0 or host.nowMs() - t0 < 5000) return;
    @atomicStore(f64, &tick_at, 0, .monotonic);
    stack("game", game_live.?.*, game_esp + 0x100);
}
var tick_at: f64 = 0; // the PC's time when the game thread went back to work
var game_esp: u32 = 0;
var game_live: ?*volatile u32 = null;

fn stack(who: []const u8, now: u32, end: u32) void {
    std.debug.print("[HARNESS] the {s} thread is stuck:", .{who});
    var at = now;
    while (at < end) : (at += 4) {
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
    if (stepped and !in_chip) chip(5_334_000); // in_chip: asked from the chip's own interrupt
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
            var now: [18]u8 = undefined;
            try r.readSliceAll(&now);
            // The same buttons go on as they were: let go, if the game made the pad (sub_0002FB90).
            if (!std.mem.eql(u8, &now, &held)) pad = now;
            held = now;
            if (!std.mem.allEqual(u8, &now, 0)) keys = false;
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
        'V' => cull_fov = @as(f32, @floatFromInt(a)) / 1000,
        'D' => @atomicStore(u32, &slow_pass, a, .monotonic),
        'F' => period_ms = @as(f64, @floatFromInt(a)) / 1000,
        'T' => {
            logic_rate.set(@floatFromInt(a));
            logic_rate.tick(0);
        },
        'C' => {
            gl_hle.finishDrawing();
            shots = @min(a, 8);
        },
        'E' => {
            try w.writeInt(u32, swap_from, .little);
            return w.writeInt(u32, g_esp, .little);
        },
        'M' => {
            gl_hle.finishDrawing();
            const s = gl_hle.last;
            for ([_]u32{ @bitCast(s.work_ms), @bitCast(s.render_ms), s.draws, s.uploads, gl_hle.shown }) |v| try w.writeInt(u32, v, .little);
            return;
        },
        'K', 'Y', 'L', 'G' => {
            if (op == 'K') keys = true;
            if (op == 'G') {
                menu_pad = @as([18]u8, @splat(0));
                try r.readSliceAll(&menu_pad.?);
            }
            try menus(op, a, b);
        },
        'U' => {
            try menus(op, a, b);
            const text = std.mem.span(shown);
            try w.writeInt(u32, @intCast(text.len), .little);
            return w.writeAll(text);
        },
        else => return error.BadRequest,
    }
    try w.writeByte(0);
}

extern fn ui_dump() [*:0]const u8;
var shown: [*:0]const u8 = ""; // made by the render thread: the menus are only ever its own to read

// What the render thread, which owns the window and our menus, is asked to do. The game
// thread waits for it, so nothing else needs a lock.
const Ask = struct { op: u8, a: u32, b: u32 };
var ask: Ask = undefined;
var asked: bool = false;

fn menus(op: u8, a: u32, b: u32) !void {
    if (no_pictures) return error.NothingIsDrawn;
    gl_hle.finishDrawing();
    ask = .{ .op = op, .a = a, .b = b };
    @atomicStore(bool, &asked, true, .release);
    while (@atomicLoad(bool, &asked, .acquire)) host.sleepMs(1);
}

/// Render thread, while it has no frame to draw: the input asked for, as SDL events. True
/// if the menus are to be drawn anew; menusDone then lets the game thread go on.
pub fn menusAsked() bool {
    if (!on or !@atomicLoad(bool, &asked, .acquire)) return false;
    var e: sdl.SDL_Event = std.mem.zeroes(sdl.SDL_Event);
    switch (ask.op) {
        'K' => {
            e.type = if (ask.b != 0) sdl.SDL_EVENT_KEY_DOWN else sdl.SDL_EVENT_KEY_UP;
            e.key.scancode = @intCast(ask.a);
            e.key.key = sdl.SDL_GetKeyFromScancode(@intCast(ask.a), 0, false);
            e.key.down = ask.b != 0;
            _ = sdl.SDL_PushEvent(&e);
        },
        'L' => {
            e.type = if (ask.a != 0) sdl.SDL_EVENT_WINDOW_FOCUS_GAINED else sdl.SDL_EVENT_WINDOW_FOCUS_LOST;
            _ = sdl.SDL_PushEvent(&e);
        },
        'Y' => {
            e.type = sdl.SDL_EVENT_MOUSE_MOTION;
            e.motion.x = @floatFromInt(ask.a);
            e.motion.y = @floatFromInt(ask.b);
            _ = sdl.SDL_PushEvent(&e);
            for ([_]bool{ true, false }) |down| {
                e = std.mem.zeroes(sdl.SDL_Event);
                e.type = if (down) sdl.SDL_EVENT_MOUSE_BUTTON_DOWN else sdl.SDL_EVENT_MOUSE_BUTTON_UP;
                e.button.button = 1;
                e.button.down = down;
                e.button.clicks = 1;
                e.button.x = @floatFromInt(ask.a);
                e.button.y = @floatFromInt(ask.b);
                _ = sdl.SDL_PushEvent(&e);
            }
        },
        else => {},
    }
    return true;
}

pub fn menusPicture() bool {
    return ask.op == 'U' and ask.a != 0;
}

pub fn menusDone() void {
    if (ask.op == 'U') shown = ui_dump();
    @atomicStore(bool, &asked, false, .release);
}

fn srand(seed: u32) void {
    const regs = .{ g_esp, g_eax, g_ecx, g_edx };
    g_esp -= 8;
    std.mem.writeInt(u32, d3d.ptr(g_esp + 4)[0..4], seed, .little);
    std.mem.writeInt(u32, d3d.ptr(g_esp)[0..4], 0, .little); // the return address; the lifted ret only pops it
    sub_000EA0F2();
    g_esp, g_eax, g_ecx, g_edx = regs;
}
