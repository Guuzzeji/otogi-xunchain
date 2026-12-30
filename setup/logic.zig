//! The launcher's logic that needs no window: settings.ini as a form, GitHub
//! release notes as RmlUi markup, version order. `zig build test` runs the tests.
const std = @import("std");
const windows = @import("builtin").os.tag == .windows;

/// `key = value` with comments (; or #) stripped, as otogi.exe reads it.
pub fn setting(line: []const u8) ?[2][]const u8 {
    const body = line[0 .. std.mem.indexOfAny(u8, line, "#;") orelse line.len];
    const eq = std.mem.indexOfScalar(u8, body, '=') orelse return null;
    const k = std.mem.trim(u8, body[0..eq], " \t");
    const v = std.mem.trim(u8, body[eq + 1 ..], " \t");
    if (k.len == 0) return null;
    return .{ k, v };
}

/// One setting of settings.ini and the comment block just above it.
pub const Entry = struct { key: []const u8, value: []const u8, help: []const u8 };

/// Every `key = value` line (empty values too: "keep the default") with its
/// help: the `;` lines right above it, joined with spaces. Slices into `text`
/// except help, which is allocated.
pub fn entries(gpa: std.mem.Allocator, text: []const u8) ![]Entry {
    var out: std.ArrayList(Entry) = .empty;
    var help: std.ArrayList(u8) = .empty;
    defer help.deinit(gpa);
    var it = std.mem.splitScalar(u8, text, '\n');
    while (it.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        if (line.len == 0) {
            help.clearRetainingCapacity();
        } else if (line[0] == ';' or line[0] == '#') {
            const c = std.mem.trim(u8, line[1..], " \t");
            if (help.items.len != 0 and c.len != 0) try help.append(gpa, ' ');
            try help.appendSlice(gpa, c);
        } else if (setting(line)) |kv| {
            try out.append(gpa, .{ .key = kv[0], .value = kv[1], .help = try gpa.dupe(u8, help.items) });
            help.clearRetainingCapacity();
        }
    }
    return out.toOwnedSlice(gpa);
}

/// `text` with `key`'s line set to `key = value` (the rest untouched); a key it
/// lacks goes at the end.
pub fn withValue(gpa: std.mem.Allocator, text: []const u8, key: []const u8, value: []const u8) ![]u8 {
    var out: std.Io.Writer.Allocating = .init(gpa);
    const w = &out.writer;
    var found = false;
    var it = std.mem.splitScalar(u8, text, '\n');
    var first = true;
    while (it.next()) |raw| {
        if (!first) try w.writeByte('\n');
        first = false;
        const cr = std.mem.endsWith(u8, raw, "\r");
        if (setting(raw)) |kv| if (!found and std.mem.eql(u8, kv[0], key)) {
            found = true;
            try w.print("{s} = {s}{s}", .{ key, value, if (cr) "\r" else "" });
            continue;
        };
        try w.writeAll(raw);
    }
    if (!found) {
        if (text.len != 0 and text[text.len - 1] != '\n') try w.writeByte('\n');
        try w.print("{s} = {s}\n", .{ key, value });
    }
    return out.toOwnedSlice();
}

/// Settings the forms know (the launcher's, the game's F10 page): a label and
/// proper controls. Others get a text field (in the game, a toggle if 0 or 1).
pub const Opt = struct { v: []const u8, label: []const u8 };
pub const Known = struct {
    key: []const u8,
    label: []const u8,
    kind: enum { chips, toggle, stepper, text, resolution, bind, action },
    opts: []const Opt = &.{},
    def: []const u8 = "", // a control binding's default (key_*, pad_*, mouse_*); "" for the rest
    summary: bool = false, // on the launcher's Play page Settings tile
    live: bool = false, // the game's F10 page applies it at once (src/settings_menu.zig)
    tab: Tab = .other, // the game's F10 page shows one tab at a time
};
pub const Tab = enum { display, graphics, camera, keyboard, controller, other };
const base_known = [_]Known{
    .{ .key = "window", .label = "Window mode", .kind = .chips, .summary = true, .live = true, .opts = &.{ .{ .v = "0", .label = "Window" }, .{ .v = "1", .label = "Borderless" }, .{ .v = "2", .label = "Fullscreen" } }, .tab = .display },
    .{ .key = "resolution", .label = "Fullscreen resolution", .kind = .resolution, .live = true, .tab = .display },
    .{ .key = "scale", .label = "Internal resolution", .kind = .chips, .summary = true, .opts = &.{ .{ .v = "1", .label = "1x (640x480)" }, .{ .v = "2", .label = "2x" }, .{ .v = "3", .label = "3x" }, .{ .v = "4", .label = "4x" } }, .tab = .display },
    .{ .key = "widescreen", .label = "Widescreen (16:9)", .kind = .toggle, .tab = .display },
    .{ .key = "framerate", .label = "Frame rate", .kind = .chips, .summary = true, .live = true, .opts = &.{ .{ .v = "0", .label = "Monitor's" }, .{ .v = "30", .label = "30 (original)" }, .{ .v = "60", .label = "60" }, .{ .v = "120", .label = "120" }, .{ .v = "144", .label = "144" } }, .tab = .display },
    .{ .key = "logic_fps", .label = "Game steps a second (experimental)", .kind = .chips, .opts = &.{ .{ .v = "30", .label = "30 (original)" }, .{ .v = "60", .label = "60" }, .{ .v = "72", .label = "72" } }, .tab = .display },
    .{ .key = "vsync", .label = "V-sync", .kind = .toggle, .live = true, .tab = .display },
    // Windows: ANGLE's backends. Linux: the system's GL ES, or Vulkan through Mesa's Zink (gl_hle.glInit).
    .{ .key = "gfx", .label = "Graphics backend", .kind = .chips, .opts = if (windows) &.{ .{ .v = "d3d11", .label = "Direct3D 11" }, .{ .v = "vulkan", .label = "Vulkan" }, .{ .v = "gl", .label = "OpenGL" } } else &.{ .{ .v = "gl", .label = "OpenGL ES" }, .{ .v = "vulkan", .label = "Vulkan (Zink)" } }, .tab = .graphics },
    .{ .key = "texture_filter", .label = "Texture filtering", .kind = .chips, .live = true, .tab = .graphics, .opts = &.{ .{ .v = "0", .label = "Original" }, .{ .v = "1", .label = "Trilinear" }, .{ .v = "4", .label = "4x anisotropic" }, .{ .v = "8", .label = "8x" }, .{ .v = "16", .label = "16x" } } },
    .{ .key = "fov", .label = "Field of view", .kind = .chips, .live = true, .tab = .graphics, .opts = &.{ .{ .v = "1", .label = "Original" }, .{ .v = "1.1", .label = "+10%" }, .{ .v = "1.2", .label = "+20%" }, .{ .v = "1.3", .label = "+30%" }, .{ .v = "1.4", .label = "+40%" } } },
    .{ .key = "mist_depth", .label = "Ground mist stays behind the ground", .kind = .toggle, .tab = .graphics },
    .{ .key = "cam_invert", .label = "Modern right-stick camera", .kind = .toggle, .live = true, .tab = .camera },
    .{ .key = "cam_invert_y", .label = "Invert camera up/down", .kind = .toggle, .live = true, .tab = .camera },
    .{ .key = "cam_speed", .label = "Camera speed", .kind = .chips, .live = true, .tab = .camera, .opts = &.{ .{ .v = "1", .label = "Original" }, .{ .v = "1.5", .label = "1.5x" }, .{ .v = "2", .label = "2x" }, .{ .v = "3", .label = "3x" } } },
    .{ .key = "mouse_camera", .label = "Mouse turns the camera", .kind = .toggle, .live = true, .tab = .camera },
    .{ .key = "show_mouse", .label = "Always show the mouse pointer", .kind = .toggle, .live = true, .tab = .camera },
    .{ .key = "draw_distance", .label = "Draw distance", .kind = .stepper, .live = true, .tab = .graphics },
    .{ .key = "fog_distance", .label = "Fog distance", .kind = .stepper, .live = true, .tab = .graphics },
    .{ .key = "metrics", .label = "Metrics while playing", .kind = .chips, .live = true, .opts = &.{ .{ .v = "0", .label = "Off" }, .{ .v = "1", .label = "Frame rate" }, .{ .v = "2", .label = "Full" } } },
    .{ .key = "metrics_corner", .label = "Metrics corner", .kind = .chips, .live = true, .opts = &.{ .{ .v = "0", .label = "Top right" }, .{ .v = "1", .label = "Top left" }, .{ .v = "2", .label = "Bottom right" }, .{ .v = "3", .label = "Bottom left" } } },
    .{ .key = "debug_menu", .label = "Debug menu at start (F1)", .kind = .toggle },
    .{ .key = "log", .label = "Write otogi.log", .kind = .toggle },
};
// ── Control bindings: settings.ini key_*, pad_* and mouse_* lines ──────────
// One line per Xbox control and device. key_<id> is a key's name (`keys`),
// pad_<id> the pad button that plays the control (`pad_slots`), mouse_<button>
// the control (an id) that mouse button plays. Empty or missing = the default,
// which is the map the game always had.

pub const Control = struct { id: []const u8, label: []const u8, key: []const u8, vk: u8, short: []const u8 };
/// The first 16 are the pad's order (pad.Pad: analog A B X Y Black White LT RT, then
/// the button bits). `key` is the default key; `vk` the Windows key code the
/// toolkit's key map (xboxrecomp input/keyboard.c) names for the control;
/// `short` what the Keyboard tab's picture writes on its key.
pub const controls = [_]Control{
    .{ .id = "a", .short = "Jump", .label = "Jump (A)", .key = "Z", .vk = 'Z' },
    .{ .id = "b", .short = "Small", .label = "Small attack (B)", .key = "X", .vk = 'X' },
    .{ .id = "x", .short = "Spell", .label = "Spell (X)", .key = "C", .vk = 'C' },
    .{ .id = "y", .short = "Great", .label = "Great attack (Y)", .key = "V", .vk = 'V' },
    .{ .id = "black", .short = "Lock", .label = "Black (lock-on)", .key = "E", .vk = 'E' },
    .{ .id = "white", .short = "Dash", .label = "White (dash)", .key = "Q", .vk = 'Q' },
    .{ .id = "lt", .short = "Lock", .label = "Left trigger (lock-on)", .key = "1", .vk = '1' },
    .{ .id = "rt", .short = "Dash", .label = "Right trigger (dash)", .key = "3", .vk = '3' },
    .{ .id = "up", .short = "D-Up", .label = "D-pad up", .key = "Up", .vk = 0x26 },
    .{ .id = "down", .short = "D-Dn", .label = "D-pad down", .key = "Down", .vk = 0x28 },
    .{ .id = "left", .short = "D-Lt", .label = "D-pad left", .key = "Left", .vk = 0x25 },
    .{ .id = "right", .short = "D-Rt", .label = "D-pad right", .key = "Right", .vk = 0x27 },
    .{ .id = "start", .short = "Start", .label = "Start (game menu)", .key = "Return", .vk = 0x0D },
    .{ .id = "back", .short = "Back", .label = "Back", .key = "Backspace", .vk = 0x08 },
    .{ .id = "ls", .short = "LS", .label = "Left stick click", .key = "Left Shift", .vk = 0x10 },
    .{ .id = "rs", .short = "RS", .label = "Right stick click", .key = "Left Ctrl", .vk = 0x11 },
    .{ .id = "ls_up", .short = "Up", .label = "Left stick up", .key = "W", .vk = 'W' },
    .{ .id = "ls_down", .short = "Down", .label = "Left stick down", .key = "S", .vk = 'S' },
    .{ .id = "ls_left", .short = "Left", .label = "Left stick left", .key = "A", .vk = 'A' },
    .{ .id = "ls_right", .short = "Right", .label = "Left stick right", .key = "D", .vk = 'D' },
    .{ .id = "rs_up", .short = "Cam U", .label = "Right stick up", .key = "I", .vk = 'I' },
    .{ .id = "rs_down", .short = "Cam D", .label = "Right stick down", .key = "K", .vk = 'K' },
    .{ .id = "rs_left", .short = "Cam L", .label = "Right stick left", .key = "J", .vk = 'J' },
    .{ .id = "rs_right", .short = "Cam R", .label = "Right stick right", .key = "L", .vk = 'L' },
};

/// The pad buttons a control can be bound to, in the order of pad.Pad's slots
/// (analog 0..7, then the button bits): SDL's button name, a short label for
/// the Controller tab's picture. By place: "a" is the bottom face button on
/// every pad.
pub const pad_slots = [16][2][]const u8{
    .{ "a", "A" },             .{ "b", "B" },              .{ "x", "X" },            .{ "y", "Y" },
    .{ "leftshoulder", "LB" }, .{ "rightshoulder", "RB" }, .{ "lefttrigger", "LT" }, .{ "righttrigger", "RT" },
    .{ "dpup", "Up" },         .{ "dpdown", "Down" },      .{ "dpleft", "Left" },    .{ "dpright", "Right" },
    .{ "start", "Start" },     .{ "back", "Back" },        .{ "leftstick", "LS" },   .{ "rightstick", "RS" },
};

pub fn padSlot(name: []const u8) ?u8 {
    for (pad_slots, 0..) |s, i| if (std.mem.eql(u8, s[0], name)) return @intCast(i);
    return null;
}

/// Mouse buttons in input.zig's order, and the control each plays by default.
pub const mouse = [5][3][]const u8{
    .{ "mouse_left", "Left button", "b" },
    .{ "mouse_middle", "Middle button", "lt" },
    .{ "mouse_right", "Right button", "y" },
    .{ "mouse_side1", "Side button 1", "x" },
    .{ "mouse_side2", "Side button 2", "rt" },
};

/// A key a control can be bound to. `sc` is SDL's scancode (USB usage numbers,
/// stable), `vk` the Windows key code the Win32 launcher sees. Left out on
/// purpose, so they cannot be bound: ";" (a comment in settings.ini), Esc (cancels, goes back), F1 and F10 (the
/// debug and pause menus), and Alt (Alt+Enter switches window mode).
const Key = struct { name: []const u8, sc: u8, vk: u8 };
const keys = blk: {
    const more = [_]Key{
        .{ .name = "Return", .sc = 40, .vk = 0x0D },      .{ .name = "Space", .sc = 44, .vk = 0x20 },
        .{ .name = "Tab", .sc = 43, .vk = 0x09 },         .{ .name = "Backspace", .sc = 42, .vk = 0x08 },
        .{ .name = "Insert", .sc = 73, .vk = 0x2D },      .{ .name = "Delete", .sc = 76, .vk = 0x2E },
        .{ .name = "Home", .sc = 74, .vk = 0x24 },        .{ .name = "End", .sc = 77, .vk = 0x23 },
        .{ .name = "PageUp", .sc = 75, .vk = 0x21 },      .{ .name = "PageDown", .sc = 78, .vk = 0x22 },
        .{ .name = "Right", .sc = 79, .vk = 0x27 },       .{ .name = "Left", .sc = 80, .vk = 0x25 },
        .{ .name = "Down", .sc = 81, .vk = 0x28 },        .{ .name = "Up", .sc = 82, .vk = 0x26 },
        .{ .name = "Left Shift", .sc = 225, .vk = 0xA0 }, .{ .name = "Right Shift", .sc = 229, .vk = 0xA1 },
        .{ .name = "Left Ctrl", .sc = 224, .vk = 0xA2 },  .{ .name = "Right Ctrl", .sc = 228, .vk = 0xA3 },
        .{ .name = "Caps Lock", .sc = 57, .vk = 0x14 },   .{ .name = "-", .sc = 45, .vk = 0xBD },
        .{ .name = "=", .sc = 46, .vk = 0xBB },           .{ .name = "[", .sc = 47, .vk = 0xDB },
        .{ .name = "]", .sc = 48, .vk = 0xDD },           .{ .name = "\\", .sc = 49, .vk = 0xDC },
        .{ .name = "'", .sc = 52, .vk = 0xDE },           .{ .name = "`", .sc = 53, .vk = 0xC0 },
        .{ .name = ",", .sc = 54, .vk = 0xBC },           .{ .name = ".", .sc = 55, .vk = 0xBE },
        .{ .name = "/", .sc = 56, .vk = 0xBF },           .{ .name = "F2", .sc = 59, .vk = 0x71 },
        .{ .name = "F3", .sc = 60, .vk = 0x72 },          .{ .name = "F4", .sc = 61, .vk = 0x73 },
        .{ .name = "F5", .sc = 62, .vk = 0x74 },          .{ .name = "F6", .sc = 63, .vk = 0x75 },
        .{ .name = "F7", .sc = 64, .vk = 0x76 },          .{ .name = "F8", .sc = 65, .vk = 0x77 },
        .{ .name = "F9", .sc = 66, .vk = 0x78 },          .{ .name = "F11", .sc = 68, .vk = 0x7A },
        .{ .name = "F12", .sc = 69, .vk = 0x7B },         .{ .name = "Keypad /", .sc = 84, .vk = 0x6F },
        .{ .name = "Keypad *", .sc = 85, .vk = 0x6A },    .{ .name = "Keypad -", .sc = 86, .vk = 0x6D },
        .{ .name = "Keypad +", .sc = 87, .vk = 0x6B },
    };
    const kp = [10][]const u8{ "Keypad 0", "Keypad 1", "Keypad 2", "Keypad 3", "Keypad 4", "Keypad 5", "Keypad 6", "Keypad 7", "Keypad 8", "Keypad 9" };
    var t: [26 + 10 + 10 + more.len]Key = undefined;
    for (0..26) |i| t[i] = .{ .name = &[_]u8{'A' + i}, .sc = 4 + i, .vk = 'A' + i };
    for (0..9) |i| t[26 + i] = .{ .name = &[_]u8{'1' + i}, .sc = 30 + i, .vk = '1' + i };
    t[35] = .{ .name = "0", .sc = 39, .vk = '0' };
    for (0..10) |i| t[36 + i] = .{ .name = kp[i], .sc = if (i == 0) 98 else 88 + i, .vk = 0x60 + i };
    for (more, 0..) |k, i| t[46 + i] = k;
    break :blk t;
};

pub fn keyScancode(name: []const u8) ?u8 {
    for (keys) |k| if (std.mem.eql(u8, k.name, name)) return k.sc;
    return null;
}

/// The key `captured` caught, by scancode (SDL) or Windows key code.
fn keyFor(by_vk: bool, n: u32) ?Key {
    for (keys) |k| if (n == (if (by_vk) k.vk else k.sc)) return k;
    return null;
}

/// The keys that played before there were bindings and still do while their
/// control is on its default key: keypad 8 4 2 6 walk, the right Shift and
/// Ctrl click the sticks. Scancode, control (index in `controls`), Windows key
/// code: their own, so they do not clash with the bound key's.
const extras = [_][3]u8{ .{ 96, 16, 0x68 }, .{ 90, 17, 0x62 }, .{ 92, 18, 0x64 }, .{ 94, 19, 0x66 }, .{ 229, 14, 0x10 }, .{ 228, 15, 0x11 } };

/// What each scancode presses for the key names bound to `controls` (empty =
/// the default): the Windows key code the toolkit's map has for that control, or
/// 0 for nothing. An unknown name leaves its control without a key.
pub fn keyTable(names: *const [controls.len][]const u8) [256]u8 {
    var t: [256]u8 = @splat(0);
    for (controls, names) |c, n| {
        if (keyScancode(if (n.len == 0) c.key else n)) |sc| t[sc] = c.vk;
    }
    for (extras) |x| {
        const n = names[x[1]];
        if (t[x[0]] == 0 and (n.len == 0 or std.mem.eql(u8, n, controls[x[1]].key))) t[x[0]] = x[2];
    }
    return t;
}

const mouse_opts = blk: {
    var o: [8]Opt = undefined;
    const short = [8][]const u8{ "A", "B", "X", "Y", "Black", "White", "LT", "RT" };
    for (0..8) |i| o[i] = .{ .v = controls[i].id, .label = short[i] };
    break :blk o;
};

fn bindingKnown() [controls.len + 16 + mouse.len]Known {
    var out: [controls.len + 16 + mouse.len]Known = undefined;
    for (controls, 0..) |c, i| out[i] = .{ .key = "key_" ++ c.id, .label = c.label, .kind = .bind, .def = c.key, .live = true, .tab = .keyboard };
    for (controls[0..16], 0..) |c, i| out[controls.len + i] = .{ .key = "pad_" ++ c.id, .label = c.label, .kind = .bind, .def = pad_slots[i][0], .live = true, .tab = .controller };
    for (mouse, 0..) |m, i| out[controls.len + 16 + i] = .{ .key = m[0], .label = m[1], .kind = .chips, .opts = &mouse_opts, .def = m[2], .live = true, .tab = .keyboard };
    return out;
}
const binding_known = blk: {
    @setEvalBranchQuota(10000);
    break :blk bindingKnown();
};

pub const known = base_known ++ binding_known ++ [_]Known{
    .{ .key = "reset_keyboard", .label = "Reset keys and mouse buttons to default", .kind = .action, .live = true, .tab = .keyboard },
    .{ .key = "reset_controller", .label = "Reset controller buttons to default", .kind = .action, .live = true, .tab = .controller },
};

pub fn isBinding(key: []const u8) bool {
    return if (knownSetting(key)) |k| k.def.len != 0 else false;
}

/// A binding's value: the file's, else the default.
fn current(es: []const Entry, key: []const u8) []const u8 {
    for (es) |e| if (std.mem.eql(u8, e.key, key) and e.value.len != 0) return e.value;
    return knownSetting(key).?.def;
}

/// Setting binding `key` to `value` takes it from the control that had it: that
/// one gets `key`'s old value (copied to `buf`). The key and value to save too.
pub fn swapped(es: []const Entry, key: []const u8, value: []const u8, buf: []u8) ?[2][]const u8 {
    if (!isBinding(key)) return null;
    const prefix = key[0 .. std.mem.indexOfScalar(u8, key, '_').? + 1];
    for (known) |k| {
        if (k.def.len == 0 or std.mem.eql(u8, k.key, key) or !std.mem.startsWith(u8, k.key, prefix)) continue;
        if (!std.mem.eql(u8, current(es, k.key), value)) continue;
        const old = current(es, key);
        if (old.len > buf.len) return null;
        @memcpy(buf[0..old.len], old);
        return .{ k.key, buf[0..old.len] };
    }
    return null;
}

/// The row being rebound: the next key or pad button goes to it ("" = none).
pub var capturing: []const u8 = "";
var capture_buf: [32]u8 = undefined;
pub fn capture(key: []const u8) void {
    capturing = if (key.len <= capture_buf.len) capture_buf[0..key.len] else "";
    @memcpy(capture_buf[0..capturing.len], key[0..capturing.len]);
}

pub const Caught = union(enum) { scancode: u32, vk: u32, slot: u32 };

/// The name to save for the capturing row when `c` was pressed, or null if it
/// does not fit: a key for a pad row or the reverse, or a key that may not be bound.
pub fn caught(c: Caught) ?[]const u8 {
    const row = capturing;
    if (std.mem.startsWith(u8, row, "key_")) return switch (c) {
        .scancode => |n| if (keyFor(false, n)) |k| k.name else null,
        .vk => |n| if (keyFor(true, n)) |k| k.name else null,
        .slot => null,
    };
    if (std.mem.startsWith(u8, row, "pad_")) return switch (c) {
        .slot => |n| if (n < pad_slots.len) pad_slots[n][0] else null,
        else => null,
    };
    return null;
}

/// `text` with the bindings of one tab (keyboard: keys and mouse buttons;
/// controller) back at their defaults.
pub fn withControlDefaults(gpa: std.mem.Allocator, text: []const u8, tab: Tab) ![]u8 {
    var cur = try gpa.dupe(u8, text);
    for (known) |k| {
        if (k.def.len == 0 or k.tab != tab) continue;
        const next = try withValue(gpa, cur, k.key, k.def);
        gpa.free(cur);
        cur = next;
    }
    return cur;
}

/// The row as the form shows it. Off Windows `gfx` has two choices and every
/// value but "vulkan" is the first: the file's own default is Windows's "d3d11".
fn shown(e: Entry) Entry {
    var r = e;
    if (!windows and std.mem.eql(u8, e.key, "gfx") and !std.mem.eql(u8, e.value, "vulkan")) r.value = "gl";
    return r;
}

test "the graphics backend row has each system's own choices" {
    const es = [_]Entry{.{ .key = "gfx", .value = "d3d11", .help = "" }};
    const rows = try tabRows(std.testing.allocator, &es, .graphics);
    defer std.testing.allocator.free(rows);
    try std.testing.expectEqualStrings(if (windows) "d3d11" else "gl", rows[0].value);
    // The page: the file's default is one of the chips, with no chip of its own beside them.
    var out: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out.deinit();
    try formRml(&out.writer, rows, &.{}, false);
    const has = struct {
        fn has(rml: []const u8, what: []const u8) bool {
            return std.mem.indexOf(u8, rml, what) != null;
        }
    }.has;
    try std.testing.expectEqual(windows, has(out.written(), ">Direct3D 11<"));
    try std.testing.expectEqual(!windows, has(out.written(), ">OpenGL ES<") and has(out.written(), ">Vulkan (Zink)<"));
    try std.testing.expectEqual(windows, has(out.written(), "d3d11"));
}

/// The rows of one tab. The Keyboard and Controller tabs have the bindings:
/// their Reset button first, then a row per binding with the file's value or
/// its default (an older settings.ini has no lines for them). `es` empty = no
/// file, no rows.
pub fn tabRows(gpa: std.mem.Allocator, es: []const Entry, tab: Tab) ![]Entry {
    var rows: std.ArrayList(Entry) = .empty;
    for (es) |e| if (tabOf(e.key) == tab and !isBinding(e.key)) try rows.append(gpa, shown(e));
    if (es.len == 0) return rows.toOwnedSlice(gpa);
    // The bindings (the tab's picture first, at the top of the page), then Reset.
    for (known) |k| if (k.tab == tab and k.def.len != 0) try rows.append(gpa, .{ .key = k.key, .value = current(es, k.key), .help = "" });
    for (known) |k| if (k.tab == tab and k.kind == .action) try rows.append(gpa, .{ .key = k.key, .value = "", .help = "" });
    return rows.toOwnedSlice(gpa);
}

/// The Controller tab's picture: the pad (art/pad.png, Kenney's Input Prompts,
/// CC0) with the buttons around it, each saying the control it plays
/// (formValues). Ids and clicks go by the button, not the control, so the
/// markup stays the same through a rebind (the focus stays put) and a click
/// binds whatever that button plays now (bindKey). Over each button of the
/// picture sits a `.part` that lights up while its callout has the focus.
/// pad_slots indexes, top to bottom: LT LB Back L-click, the d-pad; RT RB
/// Start Y X B A R-click.
const map_cols = [2][8]u8{ .{ 6, 4, 13, 14, 8, 10, 11, 9 }, .{ 7, 5, 12, 3, 2, 1, 0, 15 } };
const pad_parts = "<div class=\"pad\"><img src=\"art/pad.png\"/>" ++
    "<div class=\"part p-lefttrigger\">LT</div><div class=\"part p-righttrigger\">RT</div>" ++
    "<div class=\"part p-leftshoulder\">LB</div><div class=\"part p-rightshoulder\">RB</div>" ++
    "<div class=\"part hole p-leftstick\"/><div class=\"part hole p-rightstick\"/>" ++
    "<div class=\"part p-dpup\"/><div class=\"part p-dpdown\"/><div class=\"part p-dpleft\"/><div class=\"part p-dpright\"/>" ++
    "<div class=\"part hole p-back\"/><div class=\"part hole p-start\"/>" ++
    "<div class=\"part hole p-y\">Y</div><div class=\"part hole p-x\">X</div><div class=\"part hole p-b\">B</div><div class=\"part hole p-a\">A</div></div>";

fn padMapRml(w: *std.Io.Writer) !void {
    try w.writeAll("<div class=\"padmap fit\" data-w=\"80\" data-h=\"44\">");
    for (map_cols, [2][]const u8{ "l", "r" }) |col, side| for (col, 0..) |s, i| {
        const n = pad_slots[s][0];
        try w.print("<div class=\"btn callout {s}\" id=\"pm-{s}\" style=\"top: {d}em;\" onclick=\"bind:@{s}\"><span class=\"g\">{s}</span><span class=\"act\" id=\"pmt-{s}\"></span></div>", .{ side, n, @as(f32, @floatFromInt(i)) * 5.2, n, pad_slots[s][1], n });
    };
    try w.writeAll(pad_parts ++ "</div>");
}

/// The Keyboard tab's picture: a full keyboard, each key a control has saying
/// which (Control.short), and the controls below it, each with its key, in a
/// list that scrolls under the keyboard (the map fills the page: data-fill).
/// The focused control's key lights up: formValues gives the key a `data-c`
/// attribute naming the control, the callout's `data-light` names it too, and
/// ui_common.h's fitPictures lights the match.
/// Rows of keys: x and y of the first key in key widths, then name,
/// scancode, width (a name "" is a gap). Keys `keys` lacks are drawn dim.
const Cap = struct { []const u8, u8, f32 };
const kb_rows = [_]struct { f32, f32, []const Cap }{
    .{ 0, 0, &.{ .{ "Esc", 41, 1 }, .{ "", 0, 1 }, .{ "F1", 58, 1 }, .{ "F2", 59, 1 }, .{ "F3", 60, 1 }, .{ "F4", 61, 1 }, .{ "", 0, 0.5 }, .{ "F5", 62, 1 }, .{ "F6", 63, 1 }, .{ "F7", 64, 1 }, .{ "F8", 65, 1 }, .{ "", 0, 0.5 }, .{ "F9", 66, 1 }, .{ "F10", 67, 1 }, .{ "F11", 68, 1 }, .{ "F12", 69, 1 }, .{ "", 0, 0.25 }, .{ "PrtSc", 70, 1 }, .{ "ScrLk", 71, 1 }, .{ "Pause", 72, 1 } } },
    .{ 0, 1.25, &.{ .{ "`", 53, 1 }, .{ "1", 30, 1 }, .{ "2", 31, 1 }, .{ "3", 32, 1 }, .{ "4", 33, 1 }, .{ "5", 34, 1 }, .{ "6", 35, 1 }, .{ "7", 36, 1 }, .{ "8", 37, 1 }, .{ "9", 38, 1 }, .{ "0", 39, 1 }, .{ "-", 45, 1 }, .{ "=", 46, 1 }, .{ "Backspace", 42, 2 }, .{ "", 0, 0.25 }, .{ "Ins", 73, 1 }, .{ "Home", 74, 1 }, .{ "PgUp", 75, 1 }, .{ "", 0, 0.25 }, .{ "Num", 83, 1 }, .{ "/", 84, 1 }, .{ "*", 85, 1 }, .{ "-", 86, 1 } } },
    .{ 0, 2.25, &.{ .{ "Tab", 43, 1.5 }, .{ "Q", 20, 1 }, .{ "W", 26, 1 }, .{ "E", 8, 1 }, .{ "R", 21, 1 }, .{ "T", 23, 1 }, .{ "Y", 28, 1 }, .{ "U", 24, 1 }, .{ "I", 12, 1 }, .{ "O", 18, 1 }, .{ "P", 19, 1 }, .{ "[", 47, 1 }, .{ "]", 48, 1 }, .{ "\\", 49, 1.5 }, .{ "", 0, 0.25 }, .{ "Del", 76, 1 }, .{ "End", 77, 1 }, .{ "PgDn", 78, 1 }, .{ "", 0, 0.25 }, .{ "7", 95, 1 }, .{ "8", 96, 1 }, .{ "9", 97, 1 } } },
    .{ 0, 3.25, &.{ .{ "Caps", 57, 1.75 }, .{ "A", 4, 1 }, .{ "S", 22, 1 }, .{ "D", 7, 1 }, .{ "F", 9, 1 }, .{ "G", 10, 1 }, .{ "H", 11, 1 }, .{ "J", 13, 1 }, .{ "K", 14, 1 }, .{ "L", 15, 1 }, .{ ";", 51, 1 }, .{ "'", 52, 1 }, .{ "Enter", 40, 2.25 }, .{ "", 0, 3.5 }, .{ "4", 92, 1 }, .{ "5", 93, 1 }, .{ "6", 94, 1 } } },
    .{ 0, 4.25, &.{ .{ "Shift", 225, 2.25 }, .{ "Z", 29, 1 }, .{ "X", 27, 1 }, .{ "C", 6, 1 }, .{ "V", 25, 1 }, .{ "B", 5, 1 }, .{ "N", 17, 1 }, .{ "M", 16, 1 }, .{ ",", 54, 1 }, .{ ".", 55, 1 }, .{ "/", 56, 1 }, .{ "Shift", 229, 2.75 }, .{ "", 0, 1.25 }, .{ "Up", 82, 1 }, .{ "", 0, 1.25 }, .{ "1", 89, 1 }, .{ "2", 90, 1 }, .{ "3", 91, 1 } } },
    .{ 0, 5.25, &.{ .{ "Ctrl", 224, 1.25 }, .{ "Win", 227, 1.25 }, .{ "Alt", 226, 1.25 }, .{ "Space", 44, 6.25 }, .{ "Alt", 230, 1.25 }, .{ "Win", 231, 1.25 }, .{ "Menu", 101, 1.25 }, .{ "Ctrl", 228, 1.25 }, .{ "", 0, 0.25 }, .{ "Left", 80, 1 }, .{ "Down", 81, 1 }, .{ "Right", 79, 1 }, .{ "", 0, 0.25 }, .{ "0", 98, 2 }, .{ ".", 99, 1 } } },
    // The keypad's tall keys.
    .{ 21.5, 2.25, &.{.{ "+", 87, 1 }} },
    .{ 21.5, 4.25, &.{.{ "Enter", 88, 1 }} },
};
const kb_unit = 3.5; // em a key width (theme.rcss: .fit)
const kb_height: f32 = 6.25 * kb_unit;
const kb_map_height: f32 = kb_height + 2.4 + 8 * 4.6 + 0.5; // the list's top padding too
/// The callouts under the keyboard: indexes in `controls`, by column. The
/// left stick (walk), the right stick (camera); the face and shoulder
/// buttons; the d-pad, Start, Back and the stick clicks.
const kb_cols = [3][8]u8{ .{ 16, 17, 18, 19, 20, 21, 22, 23 }, .{ 0, 1, 2, 3, 4, 5, 6, 7 }, .{ 8, 9, 10, 11, 12, 13, 14, 15 } };

fn kbMapRml(w: *std.Io.Writer) !void {
    // Sized to show the keyboard and three rows of the list (data-h); as tall
    // as the whole list where the page has room (data-fill).
    try w.print("<div class=\"kbmap fit\" data-w=\"79\" data-h=\"{d}\" data-fill=\"{d}\"><div class=\"kblist\" style=\"top: {d}em;\">", .{ kb_height + 2.4 + 3 * 4.6 + 2.6, kb_map_height, kb_height + 2.4 });
    for (0..8) |r| for (kb_cols) |col| {
        const id = controls[col[r]].id;
        try w.print("<div class=\"btn kcall\" id=\"kb-key_{s}\" data-light=\"key_{s}\" onclick=\"bind:key_{s}\"{s}><span class=\"act\">{s}</span><span class=\"kv\" id=\"bind-key_{s}\"></span></div>", .{
            id,                                                            id,                     id,
            // RmlUi's arrow keys stay in a box that scrolls: the last row leads on to the mouse buttons.
            if (r == 7) " style=\"nav-down: #opt-mouse_left-a;\"" else "", controls[col[r]].label, id,
        });
    };
    try w.writeAll("</div><div class=\"kbd\">");
    for (kb_rows) |row| {
        var x = row[0];
        for (row[2]) |cap| {
            defer x += cap[2];
            if (cap[0].len == 0) continue;
            const tall = cap[1] == 87 or cap[1] == 88;
            try w.print("<div class=\"kc{s}\" id=\"kc-{d}\" style=\"left: {d}em; top: {d}em; width: {d}em; height: {d}em;\">{f}<div class=\"ka\" id=\"kca-{d}\"/></div>", .{
                if (keyFor(false, cap[1]) == null) " off" else "", cap[1],
                x * kb_unit,                                       row[1] * kb_unit,
                cap[2] * kb_unit - 0.4,                            @as(f32, if (tall) 2 * kb_unit else kb_unit) - 0.4,
                esc(cap[0]),                                       cap[1],
            });
        }
    }
    try w.writeAll("</div></div>");
}

/// Which control each scancode plays now (an index in `controls`, or none):
/// the bound keys, then `extras` while their control keeps its default key.
fn keyControls(es: []const Entry) [256]?u8 {
    var on: [256]?u8 = @splat(null);
    var b: [32]u8 = undefined;
    for (controls, 0..) |c, i| {
        const key = std.fmt.bufPrint(&b, "key_{s}", .{c.id}) catch continue;
        if (keyScancode(current(es, key))) |sc| on[sc] = @intCast(i);
    }
    for (extras) |x| {
        const key = std.fmt.bufPrint(&b, "key_{s}", .{controls[x[1]].id}) catch continue;
        if (on[x[0]] == null and std.mem.eql(u8, current(es, key), controls[x[1]].key)) on[x[0]] = x[1];
    }
    return on;
}

test keyControls {
    const on = keyControls(&.{ .{ .key = "key_a", .value = "X", .help = "" }, .{ .key = "key_b", .value = "Z", .help = "" } });
    try std.testing.expectEqual(0, on[27].?); // X jumps now
    try std.testing.expectEqual(1, on[29].?); // Z took Small attack
    try std.testing.expectEqual(16, on[96].?); // keypad 8 walks while W does
    try std.testing.expectEqual(null, on[41]); // Esc
}

/// The row a "bind:" click names: a key, or "@" and a pad button for the
/// control that button plays now (the Controller tab's picture).
pub fn bindKey(es: []const Entry, arg: []const u8) []const u8 {
    if (arg.len == 0 or arg[0] != '@') return arg;
    for (known) |k| {
        if (std.mem.startsWith(u8, k.key, "pad_") and std.mem.eql(u8, current(es, k.key), arg[1..])) return k.key;
    }
    return "";
}

/// A binding's value as the row shows it.
fn bindLabel(key: []const u8, value: []const u8) []const u8 {
    if (std.mem.eql(u8, key, capturing)) return "Press a key";
    return value;
}

pub const distances = [_]f32{ 0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4, 6, 8 };

pub fn knownSetting(key: []const u8) ?Known {
    for (known) |k| if (std.mem.eql(u8, k.key, key)) return k;
    return null;
}

/// The next or the previous of an enum's values, wrapping around: LB / RB
/// through tabs and pages.
pub fn cycle(comptime E: type, e: E, forward: bool) E {
    const n = std.meta.tags(E).len;
    return @enumFromInt((@as(usize, @intFromEnum(e)) + if (forward) 1 else n - 1) % n);
}

test cycle {
    try std.testing.expectEqual(Tab.graphics, cycle(Tab, .display, true));
    try std.testing.expectEqual(Tab.other, cycle(Tab, .display, false));
    try std.testing.expectEqual(Tab.display, cycle(Tab, .other, true));
}

/// The F10 page's tab for a setting; keys the table lacks go under Other.
pub fn tabOf(key: []const u8) Tab {
    return if (knownSetting(key)) |k| k.tab else .other;
}

test tabOf {
    try std.testing.expectEqual(Tab.graphics, tabOf("texture_filter"));
    try std.testing.expectEqual(Tab.other, tabOf("new_one"));
}

/// A stepper's next value: the next of `distances` up or down from `now`
/// (empty or unreadable = 1).
pub fn stepDistance(now: []const u8, up: bool) f32 {
    const v = std.fmt.parseFloat(f32, now) catch 1;
    var i: usize = 0;
    while (i + 1 < distances.len and distances[i] < v - 0.01) i += 1;
    i = if (up) @min(i + 1, distances.len - 1) else i -| 1;
    return distances[i];
}

test stepDistance {
    try std.testing.expectEqual(1.25, stepDistance("1", true));
    try std.testing.expectEqual(0.75, stepDistance("", false));
    try std.testing.expectEqual(8, stepDistance("8", true));
    try std.testing.expectEqual(0.25, stepDistance("0.25", false));
}

/// A row's control: the table's, else a toggle for 0 or 1, a text field for anything else.
pub fn kindOf(e: Entry) @FieldType(Known, "kind") {
    if (knownSetting(e.key)) |k| return k.kind;
    return if (std.mem.eql(u8, e.value, "0") or std.mem.eql(u8, e.value, "1")) .toggle else .text;
}

/// The settings form (setup/ui/theme.rcss), one row per entry: the launcher's
/// Settings page and the game's F10 page. Only its shape: values go on by id
/// (formValues), so a change keeps the controller's focus where it is.
/// `restart` marks the rows the game applies only at its next start. Clicks
/// come back as formCommand's commands. `modes` are "1920x1080".
pub fn formRml(w: *std.Io.Writer, es: []const Entry, modes: []const [12:0]u8, restart: bool) !void {
    for (es) |e| {
        const k = knownSetting(e.key);
        const kind = kindOf(e);
        const later = restart and !(if (k) |x| x.live else false);
        if (std.mem.startsWith(u8, e.key, "pad_")) { // the Controller tab: one picture for every pad row
            if (std.mem.eql(u8, e.key, "pad_a")) try padMapRml(w);
            continue;
        }
        if (std.mem.startsWith(u8, e.key, "key_")) { // the Keyboard tab: one picture for every key row
            if (std.mem.eql(u8, e.key, "key_a")) try kbMapRml(w);
            continue;
        }
        if (std.mem.eql(u8, e.key, "mouse_left")) try w.writeAll("<div class=\"group\">Mouse buttons</div>");
        try w.print("<div class=\"setting{s}\"><div class=\"what\"><div class=\"label\">{f}{s}</div><div class=\"help\">{f}</div></div><div class=\"ctl\">", .{
            if (kind == .toggle or kind == .stepper) "" else " stack",
            esc(if (k) |x| x.label else e.key),
            if (later) "<span class=\"restart\">applies after restart</span>" else "",
            esc(e.help),
        });
        const key = esc(e.key);
        switch (kind) {
            .chips => {
                try w.writeAll("<div class=\"chips\">");
                var listed = false;
                for (k.?.opts) |o| {
                    listed = listed or std.mem.eql(u8, o.v, e.value);
                    // Up from the first mouse row, back into the key list (kbMapRml).
                    const up = if (std.mem.eql(u8, e.key, "mouse_left")) " style=\"nav-up: #kb-key_rs_right;\"" else "";
                    try w.print("<div class=\"chip\" id=\"opt-{f}-{s}\" onclick=\"set:{f}\" value=\"{s}\"{s}>{s}</div>", .{ key, o.v, key, o.v, up, o.label });
                }
                if (!listed) try w.print("<div class=\"chip\" id=\"opt-{f}-{f}\" onclick=\"set:{f}\" value=\"{f}\">{f}</div>", .{ key, esc(e.value), key, esc(e.value), esc(e.value) });
                try w.writeAll("</div>");
            },
            .bind => try w.print("<div class=\"btn bind\" id=\"bind-{f}\" onclick=\"bind:{f}\"></div>", .{ key, key }),
            .action => try w.print("<div class=\"btn\" onclick=\"reset-controls\" value=\"{s}\">Reset</div>", .{@tagName(k.?.tab)}),
            .toggle => try w.print("<div class=\"toggle\" id=\"opt-{f}\" onclick=\"toggle:{f}\"><div class=\"knob\"/></div>", .{ key, key }),
            .stepper => try w.print("<div class=\"row stepper\"><div class=\"btn\" onclick=\"step:{f}\" value=\"-\">&#x2212;</div><div class=\"val\" id=\"val-{f}\"></div><div class=\"btn\" onclick=\"step:{f}\" value=\"+\">+</div></div>", .{ key, key, key }),
            .text => try w.print("<input type=\"text\" class=\"text\" id=\"opt-{f}\" onchange=\"set:{f}\" placeholder=\"default\"/>", .{ key, key }),
            // The monitor's own modes; Custom shows a field for any other.
            .resolution => {
                try w.writeAll("<div class=\"chips\"><div class=\"chip\" id=\"opt-resolution-desktop\" onclick=\"set:resolution\" value=\"\">Desktop's</div>");
                for (modes) |*m| {
                    const t = std.mem.sliceTo(m, 0);
                    const x = std.mem.indexOfScalar(u8, t, 'x') orelse continue;
                    try w.print("<div class=\"chip\" id=\"opt-resolution-{s}\" onclick=\"set:resolution\" value=\"{s}\">{s} &#x00D7; {s}</div>", .{ t, t, t[0..x], t[x + 1 ..] });
                }
                try w.writeAll("<div class=\"chip\" id=\"opt-resolution-custom\" onclick=\"res-custom\">Custom</div></div><input type=\"text\" class=\"text custom\" id=\"opt-resolution\" onchange=\"res-text\" placeholder=\"Width x height, such as 1920x1080\"/>");
            },
        }
        try w.writeAll("</div></div>");
    }
}

/// The launcher's icons are Segoe MDL2 Assets code points (Windows only, not ours
/// to ship). On Linux: Unicode symbols, drawn by a system font that has them all
/// (fontconfig asked for `icon_charset`, under the MDL2 family name; main.zig).
/// Every icon in launcher.rml or main.zig needs a line here: the test below checks.
pub const icon_map = [_][2][]const u8{
    .{ "&#xE921;", "&#x2500;" }, .{ "&#xE922;", "&#x25A1;" }, .{ "&#xE8BB;", "&#x2715;" }, // minimize, maximize, close
    .{ "&#xE768;", "&#x25B6;" }, .{ "&#xE896;", "&#x2193;" }, .{ "&#xE713;", "&#x2699;" }, // play, install, settings
    .{ "&#xE74E;", "&#x25A3;" }, .{ "&#xE789;", "&#x2605;" }, .{ "&#xE897;", "?" }, // saves, what's new, help
    .{ "&#xEBE8;", "&#x2691;" }, .{ "&#xE8BD;", "&#x2709;" }, .{ "&#xE7FC;", "&#x25C6;" }, // bug, question, game save
    .{ "&#xE707;", "&#x25C7;" }, .{ "&#xE70E;", "&#x25B4;" }, .{ "&#xE7E8;", "&#x2715;" }, // stage data, version menu, quit
    .{ "&#xE73E;", "&#x2713;" }, .{ "&#xE783;", "!" }, // done, failed (Install)
};
pub const icon_charset = "2500 25a1 2715 25b6 2193 2699 25a3 2605 2691 2709 25c6 25c7 25b4 2713";

/// `s` with each MDL2 icon swapped for its Linux symbol, written to `w`.
pub fn mapIcons(w: *std.Io.Writer, s: []const u8) !void {
    var i: usize = 0;
    while (std.mem.indexOfPos(u8, s, i, "&#xE")) |at| {
        try w.writeAll(s[i..at]);
        const m = for (icon_map) |m| (if (std.mem.startsWith(u8, s[at..], m[0])) break m) else [2][]const u8{ "&#xE", "&#xE" };
        try w.writeAll(m[1]);
        i = at + m[0].len;
    }
    try w.writeAll(s[i..]);
}

test mapIcons {
    var buf: [64]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    try mapIcons(&w, "v1<span>&#xE70E;</span>&#xE000;");
    try std.testing.expectEqualStrings("v1<span>&#x25B4;</span>&#xE000;", w.buffered());
}

test "every icon in the launcher has a Linux symbol, and the icon font is asked for it" {
    for ([_][]const u8{ @embedFile("ui/launcher.rml"), @embedFile("main.zig") }) |src| {
        var i: usize = 0;
        while (std.mem.indexOfPos(u8, src, i, "&#xE")) |at| : (i = at + 1) {
            // An icon is &#xEhhh; (the private use area MDL2 draws from).
            if (at + 8 > src.len or src[at + 7] != ';') continue;
            const code = src[at .. at + 8];
            const m = for (icon_map) |m| (if (std.mem.eql(u8, m[0], code)) break m) else {
                std.debug.print("icon {s} has no line in logic.icon_map: a box on Linux\n", .{code});
                return error.UnmappedIcon;
            };
            if (!std.mem.startsWith(u8, m[1], "&#x")) continue; // plain text, any font has it
            var hex: [8]u8 = undefined;
            const want = std.ascii.lowerString(&hex, m[1][3 .. m[1].len - 1]);
            if (std.mem.indexOf(u8, icon_charset, want) == null) {
                std.debug.print("symbol {s} for {s} is not in icon_charset: the font picked may lack it\n", .{ m[1], code });
                return error.SymbolNotInCharset;
            }
        }
    }
}

// Both UI hosts have these (setup/window.cpp, src/ui.cpp): by element id, the
// markup inside, a class on or off, a text field's value. Unchanged costs nothing.
extern fn ui_set(id: [*:0]const u8, rml: [*:0]const u8) void;
extern fn ui_class(id: [*:0]const u8, class: [*:0]const u8, on: bool) void;
extern fn ui_value(id: [*:0]const u8, value: [*:0]const u8) void;
extern fn ui_attr(id: [*:0]const u8, name: [*:0]const u8, value: ?[*:0]const u8) void;

/// formRml's controls set to the values. `custom`: the resolution's Custom
/// field is open.
pub fn formValues(es: []const Entry, modes: []const [12:0]u8, custom: bool) void {
    const Ui = struct {
        const class = ui_class;
        const value = ui_value;
        const text = ui_set;
    };
    for (es) |e| {
        var b: [160]u8 = undefined;
        var v: [160]u8 = undefined;
        const z = std.fmt.bufPrintSentinel;
        const val = z(&v, "{s}", .{e.value}, 0) catch continue;
        switch (kindOf(e)) {
            .chips => for (knownSetting(e.key).?.opts) |o| {
                Ui.class(z(&b, "opt-{s}-{s}", .{ e.key, o.v }, 0) catch continue, "on", std.mem.eql(u8, o.v, e.value));
            },
            .toggle => Ui.class(z(&b, "opt-{s}", .{e.key}, 0) catch continue, "on", std.mem.eql(u8, e.value, "1")),
            .bind => if (!std.mem.startsWith(u8, e.key, "pad_")) {
                Ui.text(z(&b, "bind-{s}", .{e.key}, 0) catch continue, z(&v, "{f}", .{esc(bindLabel(e.key, e.value))}, 0) catch continue);
                if (std.mem.eql(u8, e.key, "key_a")) { // the picture: what each key plays (kbMapRml)
                    const on = keyControls(es);
                    for (kb_rows) |row| for (row[2]) |cap| {
                        if (cap[0].len == 0 or keyFor(false, cap[1]) == null) continue;
                        const c = on[cap[1]];
                        Ui.text(z(&b, "kca-{d}", .{cap[1]}, 0) catch continue, if (c) |i| z(&v, "{s}", .{controls[i].short}, 0) catch continue else "");
                        ui_attr(z(&b, "kc-{d}", .{cap[1]}, 0) catch continue, "data-c", if (c) |i| (z(&v, "key_{s}", .{controls[i].id}, 0) catch continue).ptr else null);
                    };
                }
            } else if (std.mem.eql(u8, e.key, "pad_a")) for (pad_slots) |slot| {
                // The picture: what each button plays (padMapRml).
                const key = bindKey(es, z(&v, "@{s}", .{slot[0]}, 0) catch continue);
                const label = if (key.len == 0) "" else if (std.mem.eql(u8, key, capturing)) "Press a button (Esc cancels)" else knownSetting(key).?.label;
                Ui.text(z(&b, "pmt-{s}", .{slot[0]}, 0) catch continue, z(&v, "{f}", .{esc(label)}, 0) catch continue);
            },
            .action => {},
            .stepper => Ui.text(z(&b, "val-{s}", .{e.key}, 0) catch continue, z(&v, "{s}x", .{if (e.value.len == 0) "1" else e.value}, 0) catch continue),
            .text => Ui.value(z(&b, "opt-{s}", .{e.key}, 0) catch continue, val),
            .resolution => {
                const listed = e.value.len == 0 or for (modes) |*m| (if (std.mem.eql(u8, std.mem.sliceTo(m, 0), e.value)) break true) else false;
                const open = custom or !listed;
                Ui.class("opt-resolution-desktop", "on", !open and e.value.len == 0);
                for (modes) |*m| {
                    const t = std.mem.sliceTo(m, 0);
                    Ui.class(z(&b, "opt-resolution-{s}", .{t}, 0) catch continue, "on", !open and std.mem.eql(u8, t, e.value));
                }
                Ui.class("opt-resolution-custom", "on", open);
                Ui.class("opt-resolution", "hidden", !open);
                Ui.value("opt-resolution", val);
            },
        }
    }
}

/// A form click (formRml's on* commands) as the key and value to save, or null
/// for any other command. `buf` holds a stepped value.
pub fn formCommand(es: []const Entry, cmd: []const u8, val: []const u8, buf: []u8) ?[2][]const u8 {
    const now = struct {
        fn f(list: []const Entry, key: []const u8) []const u8 {
            return for (list) |e| (if (std.mem.eql(u8, e.key, key)) break e.value) else "";
        }
    }.f;
    if (std.mem.startsWith(u8, cmd, "set:")) return .{ cmd[4..], val };
    if (std.mem.eql(u8, cmd, "res-text")) return .{ "resolution", val };
    if (std.mem.startsWith(u8, cmd, "toggle:")) return .{ cmd[7..], if (std.mem.eql(u8, now(es, cmd[7..]), "1")) "0" else "1" };
    if (std.mem.startsWith(u8, cmd, "step:"))
        return .{ cmd[5..], std.fmt.bufPrint(buf, "{d}", .{stepDistance(now(es, cmd[5..]), !std.mem.eql(u8, val, "-"))}) catch return null };
    return null;
}

test formCommand {
    const es = [_]Entry{ .{ .key = "vsync", .value = "1", .help = "" }, .{ .key = "draw_distance", .value = "1", .help = "" } };
    var b: [16]u8 = undefined;
    const t = formCommand(&es, "toggle:vsync", "", &b).?;
    try std.testing.expectEqualStrings("vsync", t[0]);
    try std.testing.expectEqualStrings("0", t[1]);
    try std.testing.expectEqualStrings("1.25", formCommand(&es, "step:draw_distance", "+", &b).?[1]);
    try std.testing.expectEqualStrings("60", formCommand(&es, "set:framerate", "60", &b).?[1]);
    try std.testing.expectEqual(null, formCommand(&es, "close", "", &b));
}

test formRml {
    var buf: [4096]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    const es = [_]Entry{ .{ .key = "framerate", .value = "60", .help = "Frames <shown>" }, .{ .key = "scale", .value = "2", .help = "" }, .{ .key = "new_one", .value = "0", .help = "" } };
    try formRml(&w, &es, &.{}, true);
    const s = w.buffered();
    try std.testing.expect(std.mem.indexOf(u8, s, "id=\"opt-framerate-60\" onclick=\"set:framerate\"") != null);
    try std.testing.expect(std.mem.indexOf(u8, s, "Frames &lt;shown&gt;") != null);
    // scale and the unknown key are not live; an unknown 0/1 key is a toggle.
    try std.testing.expectEqual(2, std.mem.count(u8, s, "applies after restart"));
    try std.testing.expect(std.mem.indexOf(u8, s, "class=\"toggle\" id=\"opt-new_one\"") != null);
}

/// SHA-1 of default.xbe on the redump of the USA disc: the build is made from it.
pub const xbe_sha1 = "abf12bb66fcbd9f694c223419a2309c1a5f72293";

pub fn sha1Hex(data: []const u8) [40]u8 {
    var h: [20]u8 = undefined;
    std.crypto.hash.Sha1.hash(data, &h, .{});
    return std.fmt.bytesToHex(h, .lower);
}

pub const Xbe = enum {
    /// The redump's default.xbe.
    match,
    /// The redump's with extract-xiso's media patch, which `checkXbe` undid.
    media_patched,
    /// Otogi (USA) by its certificate, but other bytes: build with a warning.
    other_dump,
    /// Not Otogi (USA): another game, or another region's release.
    wrong_game,
};

/// What a disc's default.xbe is. extract-xiso (XISOs, repacked HDD rips) turns
/// the media check's `jge` into `jmp` (one byte); that is undone in `data` when
/// it gives back the redump's exact bytes.
pub fn checkXbe(data: []u8) Xbe {
    if (std.mem.eql(u8, &sha1Hex(data), xbe_sha1)) return .match;
    if (std.mem.indexOf(u8, data, "\xE8\xCA\xFD\xFF\xFF\x85\xC0\xEB")) |i| {
        data[i + 7] = 0x7D;
        if (std.mem.eql(u8, &sha1Hex(data), xbe_sha1)) return .media_patched;
        data[i + 7] = 0xEB;
    }
    // The certificate: title ID 0x46530002 (FS-002), game region with North America.
    if (data.len < 0x11C or !std.mem.eql(u8, data[0..4], "XBEH")) return .wrong_game;
    const cert = std.mem.readInt(u32, data[0x118..0x11C], .little) -% std.mem.readInt(u32, data[0x104..0x108], .little);
    if (cert > data.len - 0xA4) return .wrong_game;
    const title = std.mem.readInt(u32, data[cert + 8 ..][0..4], .little);
    const region = std.mem.readInt(u32, data[cert + 0xA0 ..][0..4], .little);
    return if (title == 0x46530002 and region & 1 != 0) .other_dump else .wrong_game;
}

/// "0.10.0" > "0.9.2"; a leading "v" is ignored.
pub fn newer(a: []const u8, b: []const u8) bool {
    var ia = std.mem.splitScalar(u8, std.mem.trimStart(u8, a, "v"), '.');
    var ib = std.mem.splitScalar(u8, std.mem.trimStart(u8, b, "v"), '.');
    for (0..3) |_| {
        const x = std.fmt.parseInt(u32, ia.next() orelse "0", 10) catch 0;
        const y = std.fmt.parseInt(u32, ib.next() orelse "0", 10) catch 0;
        if (x != y) return x > y;
    }
    return false;
}

/// `s` percent-encoded for a URL's query (everything but A-Z a-z 0-9 - _ . ~).
pub fn urlEncode(w: *std.Io.Writer, s: []const u8) !void {
    for (s) |c| switch (c) {
        'A'...'Z', 'a'...'z', '0'...'9', '-', '_', '.', '~' => try w.writeByte(c),
        else => try w.print("%{X:0>2}", .{c}),
    };
}

/// Text made safe inside RmlUi markup.
pub fn escape(w: *std.Io.Writer, s: []const u8) !void {
    for (s) |c| switch (c) {
        '<' => try w.writeAll("&lt;"),
        '>' => try w.writeAll("&gt;"),
        '&' => try w.writeAll("&amp;"),
        '"' => try w.writeAll("&quot;"),
        else => try w.writeByte(c),
    };
}

/// Text made safe in markup: "{f}" with esc(s).
pub const Esc = struct {
    s: []const u8,
    pub fn format(e: Esc, w: *std.Io.Writer) std.Io.Writer.Error!void {
        try escape(w, e.s);
    }
};
pub fn esc(s: []const u8) Esc {
    return .{ .s = s };
}

/// A release body (CHANGELOG.md's section: `### Added`, `- item`, `**bold**`,
/// `code`, [links](url)) as RmlUi markup. CHANGELOG.md wraps its lines: a
/// plain line goes on with the item or paragraph above it.
pub fn notesRml(w: *std.Io.Writer, md: []const u8) !void {
    var open = false; // a <p> is open
    var it = std.mem.splitScalar(u8, md, '\n');
    while (it.next()) |raw| {
        const line = std.mem.trim(u8, raw, " \t\r");
        const head = std.mem.startsWith(u8, line, "#");
        const item = std.mem.startsWith(u8, line, "- ") or std.mem.startsWith(u8, line, "* ");
        if (open and (line.len == 0 or head or item)) {
            try w.writeAll("</p>");
            open = false;
        }
        if (line.len == 0) continue;
        if (head) {
            try w.writeAll("<h4>");
            try inline_(w, std.mem.trimStart(u8, line, "# "));
            try w.writeAll("</h4>");
        } else if (item) {
            try w.writeAll("<p class=\"li\">");
            try inline_(w, line[2..]);
            open = true;
        } else {
            try w.writeAll(if (open) " " else "<p>");
            try inline_(w, line);
            open = true;
        }
    }
    if (open) try w.writeAll("</p>");
}

fn inline_(w: *std.Io.Writer, s: []const u8) !void {
    var i: usize = 0;
    while (i < s.len) {
        if (std.mem.startsWith(u8, s[i..], "**")) if (std.mem.indexOfPos(u8, s, i + 2, "**")) |end| {
            try w.writeAll("<strong>");
            try escape(w, s[i + 2 .. end]);
            try w.writeAll("</strong>");
            i = end + 2;
            continue;
        };
        if (s[i] == '`') if (std.mem.indexOfScalarPos(u8, s, i + 1, '`')) |end| {
            try w.writeAll("<span class=\"code\">");
            try escape(w, s[i + 1 .. end]);
            try w.writeAll("</span>");
            i = end + 1;
            continue;
        };
        if (s[i] == '[') if (std.mem.indexOfPos(u8, s, i, "](")) |mid| if (std.mem.indexOfScalarPos(u8, s, mid, ')')) |end| {
            try escape(w, s[i + 1 .. mid]); // the link's text; the launcher opens no links
            i = end + 1;
            continue;
        };
        try escape(w, s[i .. i + 1]);
        i += 1;
    }
}

test entries {
    const gpa = std.testing.allocator;
    const text =
        "; Otogi settings.\r\n\r\n; 0 = a window,\r\n; 1 = borderless\r\nwindow = 1\r\n\r\n; Empty = desktop.\r\nresolution =\r\nscale = 2 ; inline\r\n";
    const es = try entries(gpa, text);
    defer {
        for (es) |e| gpa.free(e.help);
        gpa.free(es);
    }
    try std.testing.expectEqual(3, es.len);
    try std.testing.expectEqualStrings("window", es[0].key);
    try std.testing.expectEqualStrings("1", es[0].value);
    try std.testing.expectEqualStrings("0 = a window, 1 = borderless", es[0].help);
    try std.testing.expectEqualStrings("", es[1].value);
    try std.testing.expectEqualStrings("Empty = desktop.", es[1].help);
    try std.testing.expectEqualStrings("2", es[2].value);
    try std.testing.expectEqualStrings("", es[2].help);
}

test withValue {
    const gpa = std.testing.allocator;
    const a = try withValue(gpa, "; keep me\r\nwindow = 1\r\nscale = 2\r\n", "scale", "4");
    defer gpa.free(a);
    try std.testing.expectEqualStrings("; keep me\r\nwindow = 1\r\nscale = 4\r\n", a);
    const b = try withValue(gpa, "window = 1", "vsync", "0");
    defer gpa.free(b);
    try std.testing.expectEqualStrings("window = 1\nvsync = 0\n", b);
}

test newer {
    try std.testing.expect(newer("v0.10.0", "0.9.2"));
    try std.testing.expect(newer("1.0.0", "0.99.99"));
    try std.testing.expect(!newer("0.8.0", "v0.8.0"));
    try std.testing.expect(!newer("0.7.9", "0.8.0"));
}

test urlEncode {
    var buf: [64]u8 = undefined;
    var w: std.Io.Writer = .fixed(&buf);
    try urlEncode(&w, "a b&c=d\n**v0.8**~");
    try std.testing.expectEqualStrings("a%20b%26c%3Dd%0A%2A%2Av0.8%2A%2A~", w.buffered());
}

test checkXbe {
    // A bare header and certificate: Otogi's title ID, then the region decides.
    var x: [0x300]u8 = @splat(0);
    @memcpy(x[0..4], "XBEH");
    std.mem.writeInt(u32, x[0x104..0x108], 0x10000, .little);
    std.mem.writeInt(u32, x[0x118..0x11C], 0x10184, .little);
    std.mem.writeInt(u32, x[0x18C..0x190], 0x46530002, .little);
    std.mem.writeInt(u32, x[0x224..0x228], 1, .little);
    try std.testing.expectEqual(Xbe.other_dump, checkXbe(&x));
    std.mem.writeInt(u32, x[0x224..0x228], 2, .little); // Japan
    try std.testing.expectEqual(Xbe.wrong_game, checkXbe(&x));
    std.mem.writeInt(u32, x[0x224..0x228], 1, .little);
    std.mem.writeInt(u32, x[0x18C..0x190], 0x4D530004, .little); // another game
    try std.testing.expectEqual(Xbe.wrong_game, checkXbe(&x));
    try std.testing.expectEqual(Xbe.wrong_game, checkXbe(x[0..0x100]));

    // The real one, if this checkout has game\ extracted.
    const io = std.testing.io;
    const gpa = std.testing.allocator;
    const real = std.Io.Dir.cwd().readFileAlloc(io, "game/default.xbe", gpa, .limited(8 << 20)) catch return error.SkipZigTest;
    defer gpa.free(real);
    try std.testing.expectEqual(Xbe.match, checkXbe(real));
    const at = std.mem.indexOf(u8, real, "\xE8\xCA\xFD\xFF\xFF\x85\xC0\x7D").? + 7;
    real[at] = 0xEB; // as extract-xiso leaves it
    try std.testing.expectEqual(Xbe.media_patched, checkXbe(real));
    try std.testing.expectEqual(@as(u8, 0x7D), real[at]);
    real[at + 1] ^= 1;
    try std.testing.expectEqual(Xbe.other_dump, checkXbe(real));
}

test notesRml {
    var out: std.Io.Writer.Allocating = .init(std.testing.allocator);
    defer out.deinit();
    try notesRml(&out.writer, "### Fixed\r\n- **Black** worlds in `glow` stages,\r\n  see [#4](https://x/4).\r\n- Two.\r\n\r\nPlain <text>.");
    try std.testing.expectEqualStrings("<h4>Fixed</h4><p class=\"li\"><strong>Black</strong> worlds in <span class=\"code\">glow</span> stages, see #4.</p><p class=\"li\">Two.</p><p>Plain &lt;text&gt;.</p>", out.written());
}

test "default bindings are the map the game always had" {
    const none: [controls.len][]const u8 = @splat("");
    const t = keyTable(&none);
    // Scancodes: Z 29, X 27, C 6, V 25, Q 20, E 8, 1 30, 3 32, Return 40, Backspace 42, Left Shift 225, Left Ctrl 224, arrows 82 81 80 79.
    const want = [_][2]u8{ .{ 29, 'Z' }, .{ 27, 'X' }, .{ 6, 'C' }, .{ 25, 'V' }, .{ 20, 'Q' }, .{ 8, 'E' }, .{ 30, '1' }, .{ 32, '3' }, .{ 40, 0x0D }, .{ 42, 0x08 }, .{ 225, 0x10 }, .{ 224, 0x11 }, .{ 82, 0x26 }, .{ 81, 0x28 }, .{ 80, 0x25 }, .{ 79, 0x27 } };
    for (want) |w| try std.testing.expectEqual(w[1], t[w[0]]);
    for ([_][2]u8{ .{ 26, 'W' }, .{ 22, 'S' }, .{ 4, 'A' }, .{ 7, 'D' }, .{ 12, 'I' }, .{ 14, 'K' }, .{ 13, 'J' }, .{ 15, 'L' } }) |w| try std.testing.expectEqual(w[1], t[w[0]]);
    // The extras: keypad 8 2 4 6 and the right Shift and Ctrl.
    for ([_][2]u8{ .{ 96, 0x68 }, .{ 90, 0x62 }, .{ 92, 0x64 }, .{ 94, 0x66 }, .{ 229, 0x10 }, .{ 228, 0x11 } }) |w| try std.testing.expectEqual(w[1], t[w[0]]);
    var kb: [16]u8 = undefined;
    // Pad: the slot of each control is its own place, as input.zig read them; mouse: left B, middle LT, right Y, side X, RT.
    for (controls[0..16], 0..) |c, i| try std.testing.expectEqualStrings(pad_slots[i][0], knownSetting(try std.fmt.bufPrint(&kb, "pad_{s}", .{c.id})).?.def);
    try std.testing.expectEqualStrings("lt", knownSetting("mouse_middle").?.def);
    try std.testing.expectEqualStrings("leftshoulder", knownSetting("pad_black").?.def);
}

test "key and pad names round-trip; reserved keys have no name" {
    for (keys) |k| try std.testing.expectEqual(k.sc, keyScancode(k.name).?);
    for (keys, 0..) |k, i| for (keys[i + 1 ..]) |o| try std.testing.expect(k.sc != o.sc and !std.mem.eql(u8, k.name, o.name));
    for (pad_slots, 0..) |s, i| try std.testing.expectEqual(i, padSlot(s[0]).?);
    for ([_]u8{ 41, 58, 67, 226, 230, 51 }) |sc| { // Esc, F1, F10, Alt, ";"
        for (keys) |k| try std.testing.expect(k.sc != sc);
    }
    capture("key_a");
    try std.testing.expectEqualStrings("Space", caught(.{ .scancode = 44 }).?);
    try std.testing.expectEqualStrings("Left Shift", caught(.{ .vk = 0xA0 }).?);
    try std.testing.expectEqual(null, caught(.{ .scancode = 58 }));
    try std.testing.expectEqual(null, caught(.{ .slot = 3 }));
    capture("pad_a");
    try std.testing.expectEqualStrings("rightshoulder", caught(.{ .slot = 5 }).?);
    try std.testing.expectEqual(null, caught(.{ .scancode = 44 }));
    capture("");
}

test "a binding that collides swaps with the control that had it" {
    const es = [_]Entry{ .{ .key = "key_a", .value = "Z", .help = "" }, .{ .key = "key_b", .value = "", .help = "" } };
    var b: [32]u8 = undefined;
    const s = swapped(&es, "key_a", "X", &b).?; // X is key_b's default
    try std.testing.expectEqualStrings("key_b", s[0]);
    try std.testing.expectEqualStrings("Z", s[1]);
    try std.testing.expectEqual(null, swapped(&es, "key_a", "F", &b));
    try std.testing.expectEqualStrings("mouse_middle", swapped(&.{}, "mouse_left", "lt", &b).?[0]);
    try std.testing.expectEqual(null, swapped(&es, "window", "1", &b));
    // The keys move with it.
    var names: [controls.len][]const u8 = @splat("");
    names[0] = "X";
    names[1] = "Z";
    const t = keyTable(&names);
    try std.testing.expectEqual('X', t[29]); // Z plays B
    try std.testing.expectEqual('Z', t[27]);
}

test "reset writes every default back" {
    const out = try withControlDefaults(std.testing.allocator, "; hi\nkey_a = Space\npad_a = b\nvsync = 1\n", .keyboard);
    defer std.testing.allocator.free(out);
    const es = try entries(std.testing.allocator, out);
    defer {
        for (es) |e| std.testing.allocator.free(e.help);
        std.testing.allocator.free(es);
    }
    try std.testing.expectEqualStrings("Z", current(es, "key_a"));
    try std.testing.expectEqualStrings("1", current2(es, "vsync"));
    try std.testing.expect(std.mem.indexOf(u8, out, "pad_a = b") != null); // the Controller tab's stay
    try std.testing.expect(std.mem.indexOf(u8, out, "mouse_left = b") != null);
    const pad = try withControlDefaults(std.testing.allocator, out, .controller);
    defer std.testing.allocator.free(pad);
    try std.testing.expect(std.mem.indexOf(u8, pad, "pad_a = a") != null);
}

test "the controller picture binds what a button plays now" {
    const es = [_]Entry{ .{ .key = "pad_a", .value = "b", .help = "" }, .{ .key = "pad_b", .value = "a", .help = "" } };
    try std.testing.expectEqualStrings("pad_b", bindKey(&es, "@a"));
    try std.testing.expectEqualStrings("pad_a", bindKey(&es, "@b"));
    try std.testing.expectEqualStrings("pad_x", bindKey(&es, "@x")); // the default
    try std.testing.expectEqualStrings("key_a", bindKey(&es, "key_a"));
    const rows = try tabRows(std.testing.allocator, &es, .controller);
    defer std.testing.allocator.free(rows);
    try std.testing.expectEqualStrings("pad_a", rows[0].key);
    try std.testing.expectEqualStrings("reset_controller", rows[16].key);
    try std.testing.expectEqual(17, rows.len);
}

fn current2(es: []const Entry, key: []const u8) []const u8 {
    for (es) |e| if (std.mem.eql(u8, e.key, key)) return e.value;
    return "";
}

/// What a recomp launcher's arguments ask for (recomplauncher.json); null = open the window.
/// The disc is one argument: launchers leave it out whole when the player's copy is gone.
pub const Cli = union(enum) { play: []const u8, prepare: struct { game: []const u8, out: []const u8, supervised: bool }, usage };
/// --prepare in its second process (supervise, setup/main.zig).
pub const prepare_supervised = "--prepare-supervised";
pub fn cli(args: []const [:0]const u8) ?Cli {
    if (args.len < 2) return null;
    if (std.mem.eql(u8, args[1], "--play")) return if (args.len == 3) .{ .play = args[2] } else .usage;
    const supervised = std.mem.eql(u8, args[1], prepare_supervised);
    if (!supervised and !std.mem.eql(u8, args[1], "--prepare")) return null;
    var game: []const u8 = "";
    var out: []const u8 = "";
    var i: usize = 2;
    while (i < args.len) : (i += 1) {
        if (std.mem.startsWith(u8, args[i], "--game=")) {
            game = args[i][7..];
        } else if (std.mem.eql(u8, args[i], "--out") and i + 1 < args.len) {
            i += 1;
            out = args[i];
        } else return .usage;
    }
    return if (out.len == 0) .usage else .{ .prepare = .{ .game = game, .out = out, .supervised = supervised } };
}

test "a recomp launcher's arguments" {
    try std.testing.expectEqual(null, cli(&.{"x"}));
    try std.testing.expectEqual(null, cli(&.{ "x", "a.iso", "out" }));
    try std.testing.expectEqual(null, cli(&.{ "x", "--rebuild", "out" }));
    try std.testing.expectEqualStrings("d/Otogi", cli(&.{ "x", "--play", "d/Otogi" }).?.play);
    const p = cli(&.{ "x", "--prepare", "--game=C:/My Discs/o.iso", "--out", "d" }).?.prepare;
    try std.testing.expectEqualStrings("C:/My Discs/o.iso", p.game);
    try std.testing.expectEqualStrings("d", p.out);
    try std.testing.expectEqualStrings("", cli(&.{ "x", "--prepare", "--out", "d" }).?.prepare.game);
    try std.testing.expect(!p.supervised and cli(&.{ "x", prepare_supervised, "--out", "d" }).?.prepare.supervised);
    for ([_][]const [:0]const u8{ &.{ "x", "--play" }, &.{ "x", "--prepare" }, &.{ "x", "--prepare", "--out" }, &.{ "x", "--prepare", "--gmae=a", "--out", "d" } }) |a|
        try std.testing.expect(cli(a).? == .usage);
}

/// `path` is `dir` or inside it.
pub fn under(path: []const u8, dir: []const u8) bool {
    const d = std.mem.trimEnd(u8, dir, "/");
    return d.len != 0 and std.mem.startsWith(u8, path, d) and (path.len == d.len or path[d.len] == '/');
}

test "under" {
    try std.testing.expect(under("/tmp/.mount_a/usr/bin", "/tmp/.mount_a"));
    try std.testing.expect(under("/tmp/.mount_a", "/tmp/.mount_a/"));
    try std.testing.expect(!under("/tmp/.mount_ab/usr", "/tmp/.mount_a"));
    try std.testing.expect(!under("/home/x", ""));
}
