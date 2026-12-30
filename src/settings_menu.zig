//! The pause menu (F10, or Back+Start on a pad): Resume, Settings, Quit to
//! launcher, Quit to desktop, sized for a pad and a handheld's screen.
//! Settings is settings.ini as a form, one tab at a time, with the launcher's
//! look and controls (setup/ui/theme.rcss, logic.formRml). Each change is
//! saved at once (setup/logic.zig, the launcher's own, keeps the file's
//! comments) and put in the environment, where the game reads its settings;
//! the ones logic.known marks live apply at once, the rest at the next start.
//! The game is held while it is open (debug_menu.holdFrame). Also the metrics
//! overlay (metrics, metrics_corner). RmlUi context 0 (src/ui/settings.rml),
//! on the render thread.
const std = @import("std");
const sdl = @import("sdl");
const logic = @import("logic");
const ui = @import("ui.zig");
const gl_hle = @import("gl_hle.zig");
const cheats = @import("cheats.zig");
const debug_menu = @import("debug_menu.zig");
const input = @import("input.zig");

const host = @import("host.zig");
extern "c" fn fopen([*:0]const u8, [*:0]const u8) ?*anyopaque;
extern "c" fn fread([*]u8, usize, usize, *anyopaque) usize;
extern "c" fn fwrite([*]const u8, usize, usize, *anyopaque) usize;
extern "c" fn fclose(*anyopaque) c_int;

pub var open = false;
var shown = false; // open last frame
var metrics: ?[2]u8 = null; // metrics, metrics_corner; read again when one changes

var arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
var ini: []const u8 = &.{};
var entries: []logic.Entry = &.{};
var status: []const u8 = "";
var custom = false; // the resolution's Custom field is open
var modes: [10][12:0]u8 = undefined; // the display's resolutions, as "1920x1080"
var modes_len: usize = 0;

/// The metrics overlay (settings.ini metrics, metrics_corner): level 0 off,
/// 1 frames per second, 2 more; corner 0 top right, 1 top left, 2 bottom
/// right, 3 bottom left.
pub fn overlay() [2]u8 {
    if (metrics == null) metrics = .{ envDigit("RECOMP_METRICS", 2), envDigit("RECOMP_METRICS_CORNER", 3) };
    return metrics.?;
}

fn envDigit(name: [*:0]const u8, max: u8) u8 {
    const e = std.c.getenv(name) orelse return 0;
    return if (e[0] >= '0' and e[0] <= '0' + max) e[0] - '0' else 0;
}

/// The page or the overlay wants drawing.
pub fn wanted() bool {
    return open or overlay()[0] != 0;
}

/// settings.ini again, and the form to match it (only its values change, so
/// the focus stays where it is).
fn load() void {
    _ = arena.reset(.retain_capacity);
    const a = arena.allocator();
    ini = &.{};
    entries = &.{};
    if (fopen("settings.ini", "rb")) |f| {
        const buf = a.alloc(u8, 64 * 1024) catch return;
        ini = buf[0..fread(buf.ptr, 1, buf.len, f)];
        _ = fclose(f);
        entries = logic.entries(a, ini) catch &.{};
    }
    const rows = logic.tabRows(a, entries, tab) catch return; // the tab's rows only
    var out: std.Io.Writer.Allocating = .init(a);
    if (entries.len == 0) out.writer.writeAll("<p class=\"muted\">No settings.ini beside otogi.exe.</p>") catch return;
    logic.formRml(&out.writer, rows, modes[0..modes_len], true) catch return;
    out.writer.writeByte(0) catch return;
    ui.ui_set("list", @ptrCast(out.written().ptr));
    logic.formValues(rows, modes[0..modes_len], custom);
    ui.set("status", "{s}", .{status});
}

/// Save a change to the file as it is now, put it in the environment and
/// apply it if it can be. Render thread.
pub fn save(key: []const u8, value: []const u8) void {
    load();
    const new = logic.withValue(std.heap.page_allocator, ini, key, value) catch return;
    defer std.heap.page_allocator.free(new);
    const ok = write(new);
    std.debug.print("[SETTINGS] {s} = {s}{s}\n", .{ key, value, if (ok) "" else " (could not write settings.ini)" });
    putEnv(key, value);
    const eql = std.mem.eql;
    if (logic.isBinding(key)) input.rebind();
    if (eql(u8, key, "framerate")) gl_hle.frRate();
    if (eql(u8, key, "vsync")) gl_hle.applyVsync();
    if (eql(u8, key, "window") or eql(u8, key, "resolution")) gl_hle.applyWindow();
    if (eql(u8, key, "draw_distance") or eql(u8, key, "fog_distance")) cheats.scales_read = false;
    if (eql(u8, key, "metrics") or eql(u8, key, "metrics_corner")) metrics = null;
    if (eql(u8, key, "texture_filter")) gl_hle.tex_filter = null;
    // fov, cam_invert, cam_speed, mouse_camera and show_mouse are read from the environment as they are used.
    load();
}

/// settings.ini replaced by `new`; says so if it could not be.
fn write(new: []const u8) bool {
    const f = fopen("settings.ini", "wb") orelse {
        status = "Could not write settings.ini.";
        return false;
    };
    const ok = fwrite(new.ptr, 1, new.len, f) == new.len;
    _ = fclose(f);
    status = if (ok) "" else "Could not write settings.ini.";
    return ok;
}

/// RECOMP_<KEY>, where the game reads its settings.
fn putEnv(key: []const u8, value: []const u8) void {
    var name: [64]u8 = undefined;
    var val: [256]u8 = undefined;
    const n = std.fmt.bufPrintSentinel(&name, "RECOMP_{s}", .{key}, 0) catch return;
    for (n[7..]) |*c| c.* = std.ascii.toUpper(c.*);
    host.setEnv(n, std.fmt.bufPrintSentinel(&val, "{s}", .{value}, 0) catch return); // an empty value removes it: the default
}

/// One tab's bindings (keyboard and mouse, or controller) back to their
/// defaults: the file written once, then the game told.
fn resetControls(which: logic.Tab) void {
    load();
    if (ini.len == 0) return;
    const new = logic.withControlDefaults(std.heap.page_allocator, ini, which) catch return;
    defer std.heap.page_allocator.free(new);
    _ = write(new);
    std.debug.print("[SETTINGS] {s} controls reset to default\n", .{@tagName(which)});
    for (logic.known) |k| if (k.def.len != 0 and k.tab == which) putEnv(k.key, k.def);
    input.rebind();
    load();
}

/// A row's new value, and the control that had it takes the row's old one.
fn setBinding(key: []const u8, value: []const u8) void {
    var b: [32]u8 = undefined;
    const other = logic.swapped(entries, key, value, &b);
    save(key, value);
    if (other) |o| save(o[0], o[1]);
}

/// The display's modes, 1280x720 and up, largest first, at most 10.
fn listModes(window: *sdl.SDL_Window) void {
    modes_len = 0;
    var n: c_int = 0;
    const list = sdl.SDL_GetFullscreenDisplayModes(sdl.SDL_GetDisplayForWindow(window), &n) orelse return;
    defer sdl.SDL_free(@ptrCast(list));
    for (list[0..@intCast(n)]) |mp| {
        const md = mp.*;
        if (md.w < 1280 or md.h < 720 or modes_len == modes.len) continue;
        var b: [12:0]u8 = @splat(0);
        _ = std.fmt.bufPrint(&b, "{d}x{d}", .{ md.w, md.h }) catch continue;
        // SDL lists each size once per refresh rate.
        if (for (modes[0..modes_len]) |*x| (if (std.mem.eql(u8, x, &b)) break true) else false) continue;
        modes[modes_len] = b;
        modes_len += 1;
    }
}

/// A click on the menu (ui.take). False if it is not the menu's.
pub fn command(cmd: []const u8, val: []const u8) bool {
    const eql = std.mem.eql;
    var b: [16]u8 = undefined;
    if (logic.formCommand(entries, cmd, val, &b)) |kv| {
        if (eql(u8, cmd, "set:resolution")) custom = false;
        setBinding(kv[0], kv[1]);
    } else if (std.mem.startsWith(u8, cmd, "bind:")) {
        logic.capture(logic.bindKey(entries, cmd[5..]));
        load();
    } else if (eql(u8, cmd, "reset-controls")) {
        resetControls(std.meta.stringToEnum(logic.Tab, val) orelse return true);
    } else if (eql(u8, cmd, "res-custom")) {
        custom = true;
        load();
    } else if (eql(u8, cmd, "resume")) {
        open = false;
    } else if (eql(u8, cmd, "settings")) {
        go(.settings);
    } else if (eql(u8, cmd, "tab")) {
        tab = std.meta.stringToEnum(logic.Tab, val) orelse return false; // the debug menu has tabs too
        go(.settings);
    } else if (eql(u8, cmd, "quit-ask")) {
        to_launcher = eql(u8, val, "launcher");
        go(.confirm);
    } else if (eql(u8, cmd, "quit")) {
        quit();
    } else if (eql(u8, cmd, "back")) {
        back();
    } else return false;
    return true;
}

const View = enum { main, settings, confirm };
var view: View = .main;
var tab: logic.Tab = .display;
var to_launcher = false; // what the quit question is about
/// The launcher, beside otogi.exe in the install folder (its installSelf),
/// which is the working directory (main.zig).
const launcher = if (host.windows) "otogi-xunchain.exe" else "./otogi-xunchain-linux-x86_64";
var has_launcher = false;

/// Show a view (the settings: its current tab) and focus its first row.
fn go(v: View) void {
    const from = view;
    view = v;
    logic.capture("");
    status = "";
    ui.ui_class("panel", "wide", v == .settings);
    inline for (.{ .{ "v-main", View.main }, .{ "v-settings", View.settings }, .{ "v-confirm", View.confirm } }) |p| ui.ui_class(p[0], "hidden", v != p[1]);
    inline for (comptime std.meta.fieldNames(logic.Tab)) |t| ui.ui_class("tab-" ++ t, "on", tab == @field(logic.Tab, t));
    ui.set("title", "{s}", .{if (v == .settings) "Settings" else "Paused"});
    ui.set("status", "", .{});
    hints();
    switch (v) {
        .main => ui.ui_focus(ui.page, if (from == .settings) "b-settings" else if (from == .confirm) (if (to_launcher) "b-launcher" else "b-desktop") else "b-resume"),
        .settings => {
            custom = false;
            load();
            ui.ui_focus_first(ui.page);
        },
        .confirm => {
            ui.set("ask", "Quit to {s}?<span class=\"small\">Progress since your last save is lost.</span>", .{if (to_launcher) "the launcher" else "the desktop"});
            ui.set("b-yes", "Yes, quit to {s}", .{if (to_launcher) "launcher" else "desktop"});
            ui.ui_focus(ui.page, "b-no");
        },
    }
}

/// B or Esc: up one level; from the main list, back to the game. A row waiting
/// for a key or button stops waiting first.
fn back() void {
    if (logic.capturing.len != 0) {
        logic.capture("");
        return load();
    }
    if (view == .main) open = false else go(.main);
}

/// A key or pad button was caught for the capturing row: bind it, or say why not.
fn bindCaught(c: logic.Caught) void {
    const name = logic.caught(c) orelse {
        if (c == .slot) return;
        status = "That key cannot be used.";
        return load();
    };
    var row: [32]u8 = undefined;
    const key = row[0..logic.capturing.len];
    @memcpy(key, logic.capturing);
    logic.capture("");
    setBinding(key, name);
}

var swallow = false; // a pad button was just caught: the menu ignores the pad until it is let go

/// The pads' newly pressed `fresh` slots and every held one (input.poll): a pad
/// row takes the next button. True while the menu must not see the pad as its own.
pub fn catchPad(fresh: u16, held: u16) bool {
    const waiting = std.mem.startsWith(u8, logic.capturing, "pad_");
    if (waiting and fresh != 0) {
        bindCaught(.{ .slot = @ctz(fresh) });
        swallow = true;
    }
    if (held == 0) swallow = false;
    return swallow or std.mem.startsWith(u8, logic.capturing, "pad_");
}

/// LB / RB (Q / E): the tab before or after.
fn nextTab(forward: bool) void {
    if (view != .settings) return;
    tab = logic.cycle(logic.Tab, tab, forward);
    go(.settings);
}

/// Quit to the desktop, or start the launcher first. A launcher already open
/// comes forward instead (its win_other_instance).
fn quit() void {
    if (to_launcher and !host.startClean(launcher)) {
        status = "Could not start the launcher.";
        return ui.set("status", "{s}", .{status});
    }
    std.debug.print("[MENU] quit to {s}\n", .{if (to_launcher) "the launcher" else "the desktop"});
    std.process.exit(0); // as closing the window does
}

/// The buttons along the bottom: the pad's when one is plugged in, else the keys.
fn hints() void {
    const pad_in = @import("input.zig").connected;
    const pick, const back_key, const prev, const next = if (pad_in) .{ "A", "B", "LB", "RB" } else .{ "Enter", "Esc", "Q", "E" };
    const k = "<span class=\"key\">";
    var tabs: [128]u8 = undefined;
    ui.set("hints", "<span class=\"hint\">" ++ k ++ "{s}</span>Select</span><span class=\"hint\">" ++ k ++ "{s}</span>{s}</span>{s}", .{
        pick,
        back_key,
        if (view == .main) "Resume" else "Back",
        if (view != .settings) "" else std.fmt.bufPrint(&tabs, "<span class=\"hint\">" ++ k ++ "{s}</span>" ++ k ++ "{s}</span>Tabs</span>", .{ prev, next }) catch "",
    });
}

/// Keys while the menu is open: Esc goes back (or leaves a text field first),
/// Q and E switch tabs; the rest move and pick.
pub fn keyEvent(e: *const sdl.SDL_Event) void {
    // A key row takes the next key (Esc cancels, below).
    if (e.type == sdl.SDL_EVENT_KEY_DOWN and !e.key.repeat and e.key.scancode != sdl.SDL_SCANCODE_ESCAPE and std.mem.startsWith(u8, logic.capturing, "key_"))
        return bindCaught(.{ .scancode = @intCast(e.key.scancode) });
    if (e.type == sdl.SDL_EVENT_KEY_DOWN and !ui.ui_typing(ui.page)) switch (e.key.scancode) {
        sdl.SDL_SCANCODE_ESCAPE => return back(),
        sdl.SDL_SCANCODE_Q => return nextTab(false),
        sdl.SDL_SCANCODE_E => return nextTab(true),
        else => {},
    };
    if (e.type == sdl.SDL_EVENT_KEY_DOWN and e.key.scancode == sdl.SDL_SCANCODE_ESCAPE) return ui.ui_blur(ui.page);
    ui.ui_input(ui.page, e);
}

/// The pads' buttons while the menu is open (input.poll): d-pad and left
/// stick move, A picks, B goes back, LB and RB switch tabs.
pub fn pad(dirs: u16, a: bool, b: bool, lb: bool, rb: bool) void {
    var bits: c_int = dirs & 0xF;
    for ([_]bool{ a, b, lb, rb }, 4..) |on, i| bits |= @as(c_int, @intFromBool(on)) << @intCast(i);
    const down = ui.ui_pad(ui.page, bits);
    if (down & 32 != 0) back();
    if (down & 64 != 0) nextTab(false);
    if (down & 128 != 0) nextTab(true);
}

/// Each frame something is drawn (debug_menu.draw), before ui.frame.
pub fn draw(window: *sdl.SDL_Window) void {
    const m = overlay();
    ui.ui_show(ui.page, open or m[0] != 0);
    ui.ui_class("metrics", "hidden", m[0] == 0);
    inline for (0..4) |c| ui.ui_class("metrics", &[_:0]u8{ 'c', '0' + c }, m[1] == c);
    if (m[0] != 0) debug_menu.metricsText(m[0], window);
    ui.ui_class("page", "hidden", !open);
    defer shown = open;
    if (open and !shown) {
        listModes(window);
        has_launcher = if (fopen(launcher, "rb")) |f| fclose(f) == 0 else false;
        ui.ui_class("b-launcher", "hidden", !has_launcher);
        view = .main;
        go(.main);
    }
    if (open and shown) hints(); // a pad plugged in or out
    if (!open and shown) ui.ui_blur(ui.page);
}
