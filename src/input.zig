//! Host input through SDL3, in place of the toolkit's XInput backend
//! (input/xinput_device.c): the same five entry points, which
//! usb_gamepad_report calls for the guest pad.
//! SDL reads Xbox, PlayStation and Switch pads itself, and all of them play
//! the one guest pad (pad.merge). The render thread owns SDL: it takes the
//! events and polls the pads (gl_hle.pumpEvents), the game thread reads the
//! last state.
const std = @import("std");
const sdl = @import("sdl");
const pad = @import("pad.zig");
const settings_menu = @import("settings_menu.zig");
const cheats = @import("cheats.zig");

const host = @import("host.zig");

extern fn xbox_InputKeySet(vk: c_int, down: c_int) void;
extern fn xbox_InputKeysClear() void;
extern fn xbox_InputKeyboardPoll(out: *State) c_int;
extern fn mkb_merge(port: u32, state: *State) c_int;

/// XBOX_INPUT_STATE
const State = extern struct { packet: u32 = 0, pad: pad.Pad = .{} };

var mtx: host.Lock = .{};
var now: pad.Pad = .{}; // every host pad, merged
pub var connected = false; // a host pad is plugged in
var motors: [2]u16 = .{ 0, 0 }; // what the game last asked for
var motors_sent: [2]u16 = .{ 0, 0 };
var pads: [8]?*sdl.SDL_Gamepad = @splat(null);
var combo_held = false; // Back+Start pressed and not yet both let go
// Mouse camera (settings.ini mouse_camera): the pointer is captured while no
// menu is open; its travel turns the camera (camera()) and its buttons play.
var captured = false;
var mouse: [2]f32 = .{ 0, 0 }; // travel since the game last read the pad
var mouse_btn: u8 = 0; // held: 1 left, 2 middle, 4 right, 8 and 16 side
/// Stick floats per mouse count, before cam_speed.
const mouse_k = 0.04;
/// What each mouse button presses (bAnalogButtons): left small attack (B),
/// middle lock-on (LT), right great attack (Y), side buttons spell (X), dash (RT).
const mouse_map = [5]u3{ 1, 6, 3, 2, 7 };

/// Port 0's right stick as the game's pad read left it (manual.zig): `f` the
/// floats past its dead zone, which set how fast the camera turns, `raw` the
/// XInput values, which must be pushed for it to turn at all. Times
/// settings.ini cam_speed, plus the mouse's travel since the last read.
/// Game thread.
pub fn camera(f: *volatile [2]f32, raw: *volatile [2]i16) void {
    const speed = cheats.envScale("RECOMP_CAM_SPEED");
    mtx.lock();
    const d = mouse;
    mouse = .{ 0, 0 };
    mtx.unlock();
    const add = [2]f32{ d[0] * mouse_k * pad.camSign(false), -d[1] * mouse_k * pad.camSign(true) }; // SDL's y grows downward
    for (0..2) |i| {
        if (add[i] != 0) raw[i] = if (f[i] + add[i] > 0) 32767 else -32767;
        f[i] = (f[i] + add[i]) * speed;
    }
}

fn name(g: ?*sdl.SDL_Gamepad) [*:0]const u8 {
    const n: ?[*:0]const u8 = sdl.SDL_GetGamepadName(g);
    return n orelse "?";
}

/// Gamepad arrivals and keys (render thread).
pub fn event(e: *const sdl.SDL_Event) void {
    switch (e.type) {
        sdl.SDL_EVENT_GAMEPAD_ADDED => {
            const slot = std.mem.indexOfScalar(?*sdl.SDL_Gamepad, &pads, null) orelse return;
            const g = sdl.SDL_OpenGamepad(e.gdevice.which) orelse return;
            pads[slot] = g;
            motors_sent = .{ 0, 0 };
            std.debug.print("[INPUT] pad connected: {s}\n", .{name(g)});
        },
        sdl.SDL_EVENT_GAMEPAD_REMOVED => for (&pads) |*p| {
            if (p.* == null or sdl.SDL_GetGamepadID(p.*) != e.gdevice.which) continue;
            std.debug.print("[INPUT] pad disconnected: {s}\n", .{name(p.*)});
            sdl.SDL_CloseGamepad(p.*);
            p.* = null;
        },
        sdl.SDL_EVENT_KEY_DOWN, sdl.SDL_EVENT_KEY_UP => if (keyVk(e.key.scancode)) |vk| xbox_InputKeySet(vk, @intFromBool(e.key.down)),
        sdl.SDL_EVENT_MOUSE_MOTION => if (captured) {
            mtx.lock();
            mouse[0] += e.motion.xrel;
            mouse[1] += e.motion.yrel;
            mtx.unlock();
        },
        sdl.SDL_EVENT_MOUSE_BUTTON_DOWN, sdl.SDL_EVENT_MOUSE_BUTTON_UP => if (captured and e.button.button >= 1 and e.button.button <= 5) {
            const bit = @as(u8, 1) << @intCast(e.button.button - 1);
            mtx.lock();
            if (e.button.down) mouse_btn |= bit else mouse_btn &= ~bit;
            mtx.unlock();
        },
        // Its key-up events go elsewhere: nothing stays held.
        sdl.SDL_EVENT_WINDOW_FOCUS_LOST => {
            xbox_InputKeysClear();
            mtx.lock();
            mouse_btn = 0;
            mtx.unlock();
        },
        else => {},
    }
}

/// The Windows key code the toolkit's key map (input/keyboard.c) names.
fn keyVk(sc: sdl.SDL_Scancode) ?c_int {
    const s: c_int = @intCast(sc);
    if (s >= sdl.SDL_SCANCODE_A and s <= sdl.SDL_SCANCODE_Z) return 'A' + (s - sdl.SDL_SCANCODE_A);
    if (s >= sdl.SDL_SCANCODE_1 and s <= sdl.SDL_SCANCODE_9) return '1' + (s - sdl.SDL_SCANCODE_1);
    return switch (s) {
        sdl.SDL_SCANCODE_UP => 0x26,
        sdl.SDL_SCANCODE_DOWN => 0x28,
        sdl.SDL_SCANCODE_LEFT => 0x25,
        sdl.SDL_SCANCODE_RIGHT => 0x27,
        sdl.SDL_SCANCODE_RETURN => 0x0D,
        sdl.SDL_SCANCODE_BACKSPACE => 0x08,
        sdl.SDL_SCANCODE_LSHIFT, sdl.SDL_SCANCODE_RSHIFT => 0x10,
        sdl.SDL_SCANCODE_LCTRL, sdl.SDL_SCANCODE_RCTRL => 0x11,
        sdl.SDL_SCANCODE_KP_8 => 0x68,
        sdl.SDL_SCANCODE_KP_2 => 0x62,
        sdl.SDL_SCANCODE_KP_4 => 0x64,
        sdl.SDL_SCANCODE_KP_6 => 0x66,
        else => null,
    };
}

fn read(g: *sdl.SDL_Gamepad) pad.Pad {
    var p: pad.Pad = .{};
    // XINPUT_GAMEPAD's low byte: D-pad up down left right, Start, Back, stick clicks.
    inline for (.{ sdl.SDL_GAMEPAD_BUTTON_DPAD_UP, sdl.SDL_GAMEPAD_BUTTON_DPAD_DOWN, sdl.SDL_GAMEPAD_BUTTON_DPAD_LEFT, sdl.SDL_GAMEPAD_BUTTON_DPAD_RIGHT, sdl.SDL_GAMEPAD_BUTTON_START, sdl.SDL_GAMEPAD_BUTTON_BACK, sdl.SDL_GAMEPAD_BUTTON_LEFT_STICK, sdl.SDL_GAMEPAD_BUTTON_RIGHT_STICK }, 0..) |b, bit| {
        if (sdl.SDL_GetGamepadButton(g, b)) p.buttons |= 1 << bit;
    }
    // By place, not by label: the bottom face button is A on every pad. The
    // shoulders are Black and White, as the XInput backend had them.
    inline for (.{ sdl.SDL_GAMEPAD_BUTTON_SOUTH, sdl.SDL_GAMEPAD_BUTTON_EAST, sdl.SDL_GAMEPAD_BUTTON_WEST, sdl.SDL_GAMEPAD_BUTTON_NORTH, sdl.SDL_GAMEPAD_BUTTON_LEFT_SHOULDER, sdl.SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER }, 0..) |b, i| {
        if (sdl.SDL_GetGamepadButton(g, b)) p.analog[i] = 255;
    }
    p.analog[6] = @intCast(@max(sdl.SDL_GetGamepadAxis(g, sdl.SDL_GAMEPAD_AXIS_LEFT_TRIGGER), 0) >> 7); // 0..32767
    p.analog[7] = @intCast(@max(sdl.SDL_GetGamepadAxis(g, sdl.SDL_GAMEPAD_AXIS_RIGHT_TRIGGER), 0) >> 7);
    inline for (.{ sdl.SDL_GAMEPAD_AXIS_LEFTX, sdl.SDL_GAMEPAD_AXIS_LEFTY, sdl.SDL_GAMEPAD_AXIS_RIGHTX, sdl.SDL_GAMEPAD_AXIS_RIGHTY }, 0..) |a, i| {
        const v = sdl.SDL_GetGamepadAxis(g, a);
        p.axes[i] = if (i & 1 == 0) v else -@max(v, -32767); // SDL's Y grows downward
    }
    return p;
}

/// Read the pads and send them the rumble (render thread, after the events).
pub fn poll(window: ?*sdl.SDL_Window, menu_open: bool) void {
    const grab = !menu_open and !settings_menu.open and if (std.c.getenv("RECOMP_MOUSE_CAMERA")) |e| e[0] != '0' else true;
    if (grab != captured) {
        captured = grab;
        const ok = sdl.SDL_SetWindowRelativeMouseMode(window, grab);
        std.debug.print("[INPUT] mouse camera {s}{s}\n", .{ if (grab) "on: pointer captured" else "off: pointer free", if (ok) "" else " (failed)" });
        mtx.lock();
        mouse = .{ 0, 0 };
        mouse_btn = 0;
        mtx.unlock();
    }
    var m: pad.Pad = .{};
    var any = false;
    for (pads) |p| {
        pad.merge(&m, read(p orelse continue));
        any = true;
    }
    // Back+Start opens and closes the pause menu. The game sees neither
    // button from then until both are let go, and no pad while the menu is open.
    const combo = m.buttons & 0x30 == 0x30;
    if (combo and !combo_held) settings_menu.open = !settings_menu.open;
    if (combo) combo_held = true;
    if (m.buttons & 0x30 == 0) combo_held = false;
    if (combo_held) m.buttons &= ~@as(u16, 0x30);
    if (settings_menu.open) {
        // The menu's: d-pad or left stick moves, A picks, B goes back, LB/RB switch tabs.
        var dirs = m.buttons & 0xF;
        const dead = 16000;
        if (m.axes[1] > dead) dirs |= 1; // up (read() flips SDL's Y)
        if (m.axes[1] < -dead) dirs |= 2;
        if (m.axes[0] < -dead) dirs |= 4;
        if (m.axes[0] > dead) dirs |= 8;
        settings_menu.pad(dirs, m.analog[0] != 0, m.analog[1] != 0, m.analog[4] != 0, m.analog[5] != 0);
        m = .{};
    }
    // With a pad in hand the pointer over the game is in the way: hide it.
    // settings.ini show_mouse = 1 keeps it; the menus set their own.
    const show = if (std.c.getenv("RECOMP_SHOW_MOUSE")) |e| e[0] != '0' else false;
    const hide = any and !show;
    if (!menu_open and !settings_menu.open and sdl.SDL_CursorVisible() == hide) {
        _ = if (hide) sdl.SDL_HideCursor() else sdl.SDL_ShowCursor();
        std.debug.print("[INPUT] mouse pointer {s}\n", .{if (hide) "hidden: a pad is connected" else "shown"});
    }
    mtx.lock();
    now = m;
    connected = any;
    const want = motors;
    mtx.unlock();
    if (std.mem.eql(u16, &want, &motors_sent)) return;
    motors_sent = want;
    // ponytail: SDL's rumble ends by itself, XInput's holds: a minute is
    // longer than Otogi shakes for; resend on a timer if a title holds one.
    for (pads) |p| _ = sdl.SDL_RumbleGamepad(p orelse continue, want[0], want[1], 60_000);
}

export fn xbox_InputInit() void {}

/// Port 0 is every host pad plus the keyboard; the others are empty.
export fn xbox_InputGetState(port: u32, state: ?*State) u32 {
    const s = state orelse return 1167; // ERROR_DEVICE_NOT_CONNECTED
    if (port != 0) return 1167;
    mtx.lock();
    s.* = .{ .pad = now };
    for (mouse_map, 0..) |a, i| {
        if (mouse_btn >> @intCast(i) & 1 != 0) s.pad.analog[a] = 255;
    }
    mtx.unlock();
    var kb: State = .{};
    if (xbox_InputKeyboardPoll(&kb) != 0) pad.merge(&s.pad, kb.pad);
    _ = mkb_merge(0, s);
    return 0;
}

export fn xbox_InputSetState(port: u32, vib: ?*const [2]u16) u32 {
    if (port != 0 or vib == null) return 1167;
    mtx.lock();
    motors = vib.?.*;
    mtx.unlock();
    return 0;
}

export fn xbox_InputIsConnected(port: u32) c_int {
    return @intFromBool(port == 0 and connected);
}

/// XBOX_INPUT_CAPABILITIES: Type, SubType, Flags, then a pad and motors.
export fn xbox_InputGetCapabilities(port: u32, flags: u32, caps: ?*[26]u8) u32 {
    _ = flags;
    if (port != 0 or caps == null) return 1167;
    caps.?.* = @splat(0);
    caps.?[0] = 1; // XINPUT_DEVTYPE_GAMEPAD
    caps.?[1] = 1; // XINPUT_DEVSUBTYPE_GAMEPAD
    return 0;
}
