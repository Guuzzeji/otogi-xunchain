//! otogi-xunchain.exe, the launcher. Builds the game from the player's own disc
//! image, plays it, edits settings.ini, lists the saves, and updates itself from
//! GitHub releases (then rebuilds).
//! The build checks the ISO, extracts game\, fetches pinned Zig, the build's
//! packages (ANGLE, SDL3, RmlUi, FreeType) and Python (+ Capstone), all before the long
//! steps, lifts the XBE to C, builds, and leaves a playable folder:
//!   <out>\otogi.exe, the ANGLE DLLs, settings.ini, game\, otogi-xunchain.exe
//! Work files go to <out>\build; each finished step leaves a stamp in
//! <out>\build\.stamps, so a rerun picks up where it stopped. Once a step runs,
//! every later step runs too.
//! The window is RmlUi (setup/window.cpp; setup/window_sdl.cpp on Linux):
//! setup/ui/launcher.rml and theme.rcss, filled in by id from here.
//! A recomp launcher (recomplauncher.json) drives it with no window: --prepare
//! builds, --play starts the game (prepare, playNow).
//! Paths are written with \ and become / on Linux (os()).
const std = @import("std");
const Io = std.Io;
const w32 = std.os.windows;
const xiso = @import("xiso");
const logic = @import("logic.zig");
const png = @import("png.zig");
const host = @import("host");
const windows = host.windows;

/// A path format with \ as written, / off Windows.
inline fn os(comptime s: []const u8) []const u8 {
    if (windows) return s;
    comptime {
        var o: [s.len]u8 = s[0..s.len].*;
        std.mem.replaceScalar(u8, &o, '\\', '/');
        const f = o;
        return &f;
    }
}

/// The game's exe in the install folder.
const game_exe = if (windows) "otogi.exe" else "otogi";

extern fn ui_init(title: if (windows) [*:0]const u16 else [*:0]const u8, w: c_int, h: c_int) bool;
extern fn ui_font(path: [*:0]const u8, fallback: bool) bool;
extern fn ui_font_as(path: [*:0]const u8, family: [*:0]const u8, bold: bool) bool;
extern fn ui_load(path: [*:0]const u8) bool;
extern fn ui_frame() bool;
extern fn ui_set(id: [*:0]const u8, rml: [*:0]const u8) void;
extern fn ui_attr(id: [*:0]const u8, name: [*:0]const u8, value: ?[*:0]const u8) void;
extern fn ui_class(id: [*:0]const u8, class: [*:0]const u8, on: bool) void;
extern fn ui_value(id: [*:0]const u8, value: [*:0]const u8) void;
extern fn ui_clipboard(text: [*:0]const u8) void;
extern fn ui_focus_in(id: [*:0]const u8, force: bool) void;
extern fn ui_focus_within(id: [*:0]const u8) bool;
extern fn ui_can_scroll() bool;
extern fn win_pad() bool;
extern fn win_pick_iso(buf: [*]u8, len: c_int) bool;
extern fn win_pick_folder(buf: [*]u8, len: c_int) bool;
extern fn win_open(path: [*:0]const u8) void;
extern fn win_other_instance() bool;
extern fn win_gpu_name() [*:0]const u8;
extern "kernel32" fn GetDiskFreeSpaceExA(dir: [*:0]const u8, avail: *u64, total: ?*u64, free: ?*u64) callconv(.winapi) c_int;

fn GetTickCount64() u64 {
    return @intFromFloat(host.nowMs());
}

/// Release-time `git archive` of the repo (build.zig), and its commit.
const source_zip = @embedFile("source.zip");
const build_info = @import("build_info");
const commit = std.mem.trim(u8, @embedFile("commit.txt"), " \r\n");
/// "v0.6.0 (abc1234)": the version in build.zig.zon and the commit built.
const version = "v" ++ build_info.version ++ " (" ++ commit ++ ")";

/// Where releases are listed; OTOGI_RELEASES_URL overrides it (to test updates).
const releases_url = "https://api.github.com/repos/Guuzzeji/otogi-xunchain/releases";
/// The launcher's asset name in each release, one per OS (.github/workflows/release.yml).
const asset_name = if (windows) "otogi-xunchain.exe" else "otogi-xunchain-linux-x86_64";
/// Bug reports go to issues; questions to discussions (setup/ui/launcher.rml).
const issues_url = "https://github.com/Guuzzeji/otogi-xunchain/issues";

/// <exe dir>\otogi-setup-iso.txt: the path of the last disc image that checked out.
var remembered_buf: [1100]u8 = undefined;
var remembered: []const u8 = "otogi-setup-iso.txt";
/// game\ (2.2 GB) plus the build folder and Zig's cache, measured: ~3.5 GB.
const need_gb = 5;

const Download = struct { url: []const u8, sha256: []const u8, name: []const u8 };
const zig_dir = if (windows) "zig-x86_64-windows-0.17.0" else "zig-x86_64-linux-0.17.0";
const zig_dl: Download = if (windows) .{
    .url = "https://ziglang.org/download/0.17.0/zig-x86_64-windows-0.17.0.zip",
    .sha256 = "b5663f69581dcf391293fbf16c06cb80d81d806545ce618b4d0bab7f0eb8c428",
    .name = "zig-x86_64-windows-0.17.0.zip",
} else .{
    .url = "https://ziglang.org/download/0.17.0/zig-x86_64-linux-0.17.0.tar.xz",
    .sha256 = "1cbe9df9f27e6b78d14ccbca43b6703a404ef79ef1c463de901d7f088d4e2026",
    .name = "zig-x86_64-linux-0.17.0.tar.xz",
};
// Linux: python-build-standalone, a whole Python that runs from its folder.
const python_dl: Download = if (windows) .{
    .url = "https://www.python.org/ftp/python/3.14.7/python-3.14.7-embed-amd64.zip",
    .sha256 = "d297e5ff019966817ad8502465176139f2d3d840fa4ed84b13bed399a6ab1f15",
    .name = "python-3.14.7-embed-amd64.zip",
} else .{
    .url = "https://github.com/astral-sh/python-build-standalone/releases/download/20260929/cpython-3.14.7%2B20260929-x86_64-unknown-linux-gnu-install_only_stripped.tar.gz",
    .sha256 = "da5357f47b1d9c8d4c439004d463d893ef688a44c27438a62b47073d26d1377e",
    .name = "cpython-3.14.7-linux-x86_64.tar.gz",
};
const capstone_dl: Download = if (windows) .{
    .url = "https://files.pythonhosted.org/packages/50/e6/6f06fdb6a9ed32b2f7cd9c036b92d5324112c3ef7080f2c71efc367d40dd/capstone-5.0.9-py3-none-win_amd64.whl",
    .sha256 = "732cedbbb56d42e723f14d7af6387f1454194a820b4b96b56d1e53f865ef85d0",
    .name = "capstone-5.0.9-py3-none-win_amd64.whl",
} else .{
    .url = "https://files.pythonhosted.org/packages/d1/39/17747862222bb062e86b501f1f148d5ff589b77908b080d30f7f085cbfb7/capstone-5.0.9-py3-none-manylinux_2_17_x86_64.manylinux2014_x86_64.whl",
    .sha256 = "273fd8d747d2e35c88f91450be51a603ecfaafb00d96d9f315dcb8689c86193e",
    .name = "capstone-5.0.9-py3-none-manylinux_2_17_x86_64.manylinux2014_x86_64.whl",
};

const steps = [_][:0]const u8{ "Check the disc image", "Extract the game files", "Unpack the source code", "Download Zig and libraries", "Download Python and Capstone", "Translate the game code to C", "Compile the game", "Finish" };

// ── Shared between the UI and the worker ───────────────────────────────────
var iso_buf: [1024:0]u8 = @splat(0);
var out_buf: [1024:0]u8 = @splat(0);
var running = std.atomic.Value(bool).init(false);
var step_at = std.atomic.Value(u32).init(0);
var result: enum { none, ok, failed } = .none;
/// Uninstall running (removeGame on its own thread: build\ is many files); its error.
var removing = std.atomic.Value(bool).init(false);
var remove_err: ?[:0]const u8 = null;
var fail_msg: [256:0]u8 = @splat(0);
var ram_gb: u64 = 0;
/// The environment the build's tools get (ZIG_GLOBAL_CACHE_DIR added). Not
/// libc's setenv: std spawns from its own startup copy and would not pass it.
var env_map: *std.process.Environ.Map = undefined;
var started_ms: u64 = 0;
var finished_ms: u64 = 0;
var step_ms: u64 = 0; // when the current step started

/// Seconds each step takes on a first run, measured 2026-11-01 on a 12-core i5-12600K with a
/// fast connection (setup.log stamps each step; 8 min 15 s in all; extract is 5 s from a
/// warm cache, so 20 here). Steps already done count 0.
/// ponytail: fixed guesses; scale by the measured speed if they prove far off.
const step_secs = [_]f32{ 1, 20, 1, 30, 2, 230, 240, 1 };
var step_left: [steps.len]f32 = step_secs;

/// Cancel: the worker stops at the next step; tools die with the job (Windows)
/// or their process group (Linux: the running tool's pid, 0 between tools).
var cancel = std.atomic.Value(bool).init(false);
var cancel_armed_at: u64 = 0;
var job: ?w32.HANDLE = null;
var tool_pgid = std.atomic.Value(i32).init(0);
extern "kernel32" fn CreateJobObjectA(sa: ?*anyopaque, name: ?[*:0]const u8) callconv(.winapi) ?w32.HANDLE;
extern "kernel32" fn SetInformationJobObject(job: w32.HANDLE, class: c_int, info: *const anyopaque, len: u32) callconv(.winapi) c_int;
extern "kernel32" fn AssignProcessToJobObject(job: w32.HANDLE, process: w32.HANDLE) callconv(.winapi) c_int;
extern "kernel32" fn TerminateJobObject(job: w32.HANDLE, code: u32) callconv(.winapi) c_int;

/// Tools and everything they start live in one job. KILL_ON_JOB_CLOSE: when
/// the launcher exits (or is closed mid-build) they all die with it.
fn makeJob() void {
    // ponytail: on Linux, tools outlive a launcher closed mid-build; PR_SET_PDEATHSIG if that bites.
    if (!windows) return;
    job = CreateJobObjectA(null, null);
    var info: [144]u8 = @splat(0); // JOBOBJECT_EXTENDED_LIMIT_INFORMATION
    std.mem.writeInt(u32, info[16..20], 0x2000, .little); // BasicLimitInformation.LimitFlags = KILL_ON_JOB_CLOSE
    if (job) |j| _ = SetInformationJobObject(j, 9, &info, info.len); // JobObjectExtendedLimitInformation
}

/// Seconds left: the rest of the current step (never below a tenth of it,
/// so an overrun reads as "almost") plus every later step.
fn secsLeft() f32 {
    const at = step_at.load(.acquire);
    if (at >= steps.len) return 0;
    const in_step = @as(f32, @floatFromInt(GetTickCount64() -| step_ms)) / 1000;
    var left = @max(step_left[at] - in_step, step_left[at] * 0.1);
    for (step_left[at + 1 ..]) |v| left += v;
    return left;
}

/// "about 6 min", "about 40 s".
fn approx(buf: []u8, secs: f32) []const u8 {
    const s_: u32 = @intFromFloat(@max(secs, 0));
    if (s_ >= 90) return std.fmt.bufPrint(buf, "about {d} min", .{(s_ + 30) / 60}) catch "";
    return std.fmt.bufPrint(buf, "about {d} s", .{@max(5, (s_ + 4) / 5 * 5)}) catch "";
}

const stamp_names = [_][]const u8{ "", "extract", "source", "zig", "python", "lift", "build", "" };

/// Before a run: steps whose stamps exist cost nothing.
fn estimateFromStamps(io: Io) f32 {
    var total: f32 = 0;
    var redo = false;
    for (step_secs, stamp_names) |secs, name| {
        const have = name.len != 0 and !redo and hasStamp(io, name);
        if (name.len != 0 and !have) redo = true;
        if (!have) total += secs * slowFactor(name);
    }
    return total;
}

fn hasStamp(io: Io, name: []const u8) bool {
    var p: [1200]u8 = undefined;
    const stamp = std.fmt.bufPrint(&p, os("{s}\\build\\.stamps\\{s}"), .{ std.mem.sliceTo(&out_buf, 0), name }) catch return false;
    return if (Io.Dir.cwd().access(io, stamp, .{})) |_| true else |_| false;
}

fn slowFactor(name: []const u8) f32 {
    return if (std.mem.eql(u8, name, "build") and ram_gb != 0 and ram_gb < 16) 2.5 else 1;
}

// ── The page's files, all inside the exe (window.cpp asks through ui_file) ──
// setup/assets/art: the game's own menu textures, ripped from the disc so the
// launcher looks like the game before any disc is picked; an OFL font
// (Shippori Mincho B1 Bold, subset) for headings.
const embedded = .{
    .{ "launcher.rml", icons(@embedFile("ui/launcher.rml")) },
    .{ "theme.rcss", @embedFile("ui/theme.rcss") },
    .{ "art/title.png", @embedFile("assets/art/title.png") },
    .{ "art/raikoh.png", @embedFile("assets/art/raikoh.png") },
    .{ "art/brush.png", @embedFile("assets/art/brush.png") },
    .{ "art/pad.png", @embedFile("assets/art/pad.png") }, // Kenney's Input Prompts (CC0), the Controller tab
    .{ "ShipporiMinchoB1-Bold.ttf", @embedFile("assets/ShipporiMinchoB1-Bold.ttf") },
};

/// The page's icons (logic.icon_map) for Linux, at compile time; setRml swaps
/// the ones in markup made at run time.
const icon_charset = logic.icon_charset;
fn icons(comptime s: []const u8) []const u8 {
    if (windows) return s;
    comptime {
        @setEvalBranchQuota(10_000_000);
        var o: []const u8 = s;
        for (logic.icon_map) |m| {
            var buf: [o.len]u8 = undefined;
            const n = std.mem.replace(u8, o, m[0], m[1], &buf);
            const f = buf[0 .. o.len - n * (m[0].len - m[1].len)].*;
            o = &f;
        }
        return o;
    }
}

export fn ui_file(path: [*:0]const u8, len: *usize) ?[*]const u8 {
    const p = std.mem.span(path);
    inline for (embedded) |e| if (std.mem.eql(u8, p, e[0])) {
        len.* = e[1].len;
        return e[1].ptr;
    };
    return null;
}

/// window_sdl.cpp (Linux): an embedded PNG as premultiplied RGBA, freed with free().
export fn ui_png(path: [*:0]const u8, w: *c_int, h: *c_int) ?[*]u8 {
    var len: usize = 0;
    const data = ui_file(path, &len) orelse return null;
    const img = png.decode(std.heap.c_allocator, data[0..len]) catch return null;
    w.* = @intCast(img.w);
    h.* = @intCast(img.h);
    return img.px.ptr;
}

/// Commands from on* attributes (onclick="page" value="saves"). Queued: they
/// arrive mid-frame, while RmlUi walks the very elements a handler may replace.
const Cmd = struct { cmd: [64]u8 = undefined, cmd_len: usize = 0, val: [1100]u8 = undefined, val_len: usize = 0 };
var cmds: [16]Cmd = undefined;
var cmds_len: usize = 0;

export fn ui_event(cmd: [*:0]const u8, value: [*:0]const u8) void {
    if (cmds_len == cmds.len) return;
    const c = &cmds[cmds_len];
    const a = std.mem.span(cmd);
    const b = std.mem.span(value);
    c.cmd_len = @min(a.len, c.cmd.len);
    c.val_len = @min(b.len, c.val.len);
    @memcpy(c.cmd[0..c.cmd_len], a[0..c.cmd_len]);
    @memcpy(c.val[0..c.val_len], b[0..c.val_len]);
    cmds_len += 1;
}

const esc = logic.esc;

/// Inner markup of element `id`; on Linux its icons swapped (logic.icon_map).
/// All markup goes through here, or an icon written in Zig is a box on Linux.
fn setRml(id: [*:0]const u8, rml: [*:0]const u8) void {
    const s = std.mem.span(rml);
    if (windows or std.mem.indexOf(u8, s, "&#xE") == null) return ui_set(id, rml);
    var out: std.Io.Writer.Allocating = .init(std.heap.page_allocator);
    defer out.deinit();
    logic.mapIcons(&out.writer, s) catch return;
    out.writer.writeByte(0) catch return;
    ui_set(id, @ptrCast(out.written().ptr));
}

/// Inner markup of element `id`, formatted. window.cpp skips it if unchanged.
fn set(id: [*:0]const u8, comptime f: []const u8, args: anytype) void {
    var buf: [16 * 1024]u8 = undefined;
    setRml(id, std.fmt.bufPrintSentinel(&buf, f, args, 0) catch return);
}

fn attr(id: [*:0]const u8, name: [*:0]const u8, comptime f: []const u8, args: anytype) void {
    var buf: [256]u8 = undefined;
    ui_attr(id, name, std.fmt.bufPrintSentinel(&buf, f, args, 0) catch return);
}

fn z(buf: []u8, comptime f: []const u8, args: anytype) [:0]const u8 {
    return std.fmt.bufPrintSentinel(buf, f, args, 0) catch "";
}

pub fn main(init: std.process.Init) !void {
    host.ownEnviron(init.gpa);
    env_map = init.environ_map;
    const io = init.io;
    const gpa = init.gpa;
    // One launcher at a time (the game's Quit to launcher starts one), but an
    // update's --rebuild starts while the old one is still closing.
    const args = try init.minimal.args.toSlice(init.arena.allocator());
    ram_gb = (std.process.totalSystemMemory() catch 0) >> 30;
    if (logic.cli(args)) |cmd| std.process.exit(switch (cmd) {
        .play => |out| playNow(io, out),
        .prepare => |p| if (!windows and !p.supervised) supervise(io, args) else prepare(io, gpa, p.game, p.out),
        .usage => blk: {
            tell(io, "Usage: --prepare [--game=<disc image or folder>] --out <folder>, or --play <folder>", .{});
            break :blk 2;
        },
    });
    if (win_other_instance() and args.len == 1) return;
    if (hosted()) no_update = "Your recomp launcher keeps Otogi XUnchain up to date.";
    var exe_dir: [1024]u8 = undefined;
    var n = std.process.executableDirPath(io, &exe_dir) catch 0;
    // An AppImage opened by hand runs from a read-only mount: the folder that counts is the file's.
    // (A program started from someone else's AppImage has its APPIMAGE too, but is not under its APPDIR.)
    if (!windows) if (std.c.getenv("APPIMAGE")) |img| if (std.c.getenv("APPDIR")) |mnt| if (logic.under(exe_dir[0..n], std.mem.span(mnt))) {
        const dir = std.fs.path.dirname(std.mem.span(img)) orelse "/";
        n = (std.fmt.bufPrint(&exe_dir, "{s}", .{dir}) catch return error.NameTooLong).len;
        no_update = "Updates are in the copy in the install folder: start Otogi from there.";
    };
    // In the install folder (beside otogi.exe or game\), that is the folder;
    // anywhere else, a new Otogi folder beside the launcher.
    const here = for ([_][]const u8{ game_exe, os("game\\default.xbe"), os("build\\.stamps"), "settings.ini" }) |f| {
        var p: [1100]u8 = undefined;
        if (Io.Dir.cwd().access(io, std.fmt.bufPrint(&p, os("{s}\\{s}"), .{ exe_dir[0..n], f }) catch continue, .{})) |_| break true else |_| {}
    } else false;
    _ = std.fmt.bufPrintSentinel(&out_buf, "{s}{s}", .{ exe_dir[0..n], if (here) "" else os("\\Otogi") }, 0) catch {};
    // Opened by a recomp launcher without its setup: the folder --prepare builds in.
    if (std.c.getenv("RECOMPLAUNCHER_DATA")) |d| _ = std.fmt.bufPrintSentinel(&out_buf, os("{s}\\Otogi"), .{std.mem.span(d)}, 0) catch {};
    remembered = std.fmt.bufPrint(&remembered_buf, os("{s}\\otogi-setup-iso.txt"), .{exe_dir[0..n]}) catch remembered;
    deleteOldSelf(io);

    if (!ui_init(if (windows) std.unicode.utf8ToUtf16LeStringLiteral("Otogi XUnchain") else "Otogi XUnchain", 1280, 860)) return error.NoWindow;
    if (windows) {
        const windir = std.mem.span(std.c.getenv("WINDIR") orelse "C:\\Windows");
        for ([_][]const u8{ "segoeui.ttf", "segoeuib.ttf", "consola.ttf", "segmdl2.ttf", "seguiemj.ttf" }) |f| {
            var p: [300]u8 = undefined;
            _ = ui_font(z(&p, "{s}\\Fonts\\{s}", .{ windir, f }), std.mem.eql(u8, f, "seguiemj.ttf")); // emoji in release notes
        }
    } else for ([_]struct { [*:0]const u8, [*:0]const u8, bool }{
        // The system's sans and mono under the theme's names; the icons from a font that has them.
        .{ "sans-serif", "Segoe UI", false },
        .{ "sans-serif:bold", "Segoe UI", true },
        .{ "monospace", "Consolas", false },
        .{ ":charset=" ++ icon_charset, "Segoe MDL2 Assets", false },
    }) |q| {
        var p: [512]u8 = undefined;
        _ = ui_font_as(host.fcMatch(q[0], &p) orelse continue, q[1], q[2]);
    }
    _ = ui_font("ShipporiMinchoB1-Bold.ttf", true); // also the fallback for 御伽
    if (!ui_load("launcher.rml")) return error.NoPage;
    listModes();
    makeJob();

    var u: Ui = .{ .io = io, .gpa = gpa };
    // otogi-xunchain.exe <iso> <output folder>: start building at once.
    // otogi-xunchain.exe --rebuild <output folder>: after an update, rebuild.
    if (args.len == 3 and std.mem.eql(u8, args[1], "--rebuild")) {
        _ = try std.fmt.bufPrintSentinel(&out_buf, "{s}", .{args[2]}, 0);
        u.findIso(exe_dir[0..n]);
        for (stamp_names) |s| if (s.len != 0 and !std.mem.eql(u8, s, "extract")) {
            var p: [1200]u8 = undefined;
            Io.Dir.cwd().deleteFile(io, std.fmt.bufPrint(&p, os("{s}\\build\\.stamps\\{s}"), .{ args[2], s }) catch continue) catch {};
        };
        u.page = .install;
        u.start();
    } else if (args.len == 3) {
        _ = try std.fmt.bufPrintSentinel(&iso_buf, "{s}", .{args[1]}, 0);
        _ = try std.fmt.bufPrintSentinel(&out_buf, "{s}", .{args[2]}, 0);
        u.checkIso();
        u.page = .install;
        u.start();
    } else {
        u.findIso(exe_dir[0..n]);
    }
    u.refresh();
    if (!u.built and !running.load(.acquire)) u.page = .install;
    news.thread = std.Thread.spawn(.{}, fetchNews, .{ io, gpa }) catch null;

    while (ui_frame()) {
        if (u.thread != null and !running.load(.acquire)) {
            u.thread.?.join();
            u.thread = null;
            u.refresh();
            if (result == .ok) u.page = .play;
        }
        if (u.remover != null and !removing.load(.acquire)) {
            u.remover.?.join();
            u.remover = null;
            result = .none;
            u.manage = false;
            u.refresh();
            u.say(remove_err orelse "Otogi is uninstalled. Your saves and settings stay.");
            remove_err = null;
        }
        for (cmds[0..cmds_len]) |*c| u.handle(c.cmd[0..c.cmd_len], c.val[0..c.val_len]);
        cmds_len = 0;
        u.swallow = false;
        if (u.quit) break;
        if (news.update.load(.acquire) == .ready) return u.relaunch();
        u.tailLog();
        u.draw();
    }
}

const Page = enum { play, install, settings, saves, news, help };
const InstallState = enum { setup, building, done, failed };
const InstallTab = enum { status, build, log };
const cycle = logic.cycle;

const Ui = struct {
    io: Io,
    gpa: std.mem.Allocator,
    thread: ?std.Thread = null,
    page: Page = .play,
    log: std.ArrayList(u8) = .empty,
    log_off: u64 = 0,
    disc: union(enum) { none, unreadable, read: logic.Xbe } = .none,
    copied_at: u64 = 0,
    help_log: enum { game, build } = .game,
    /// Custom picked for the fullscreen resolution: its text field stays open.
    res_custom: bool = false,
    toast: [:0]const u8 = "",
    toast_at: u64 = 0,
    /// Refreshed every second: the game is built, its disc is extracted.
    built: bool = false,
    extracted: bool = false,
    free_gb: ?u64 = null,
    refreshed_at: u64 = 0,
    shown_page: ?Page = null,
    news_shown: bool = false,
    /// The version picked beside Play (a tag without "v"; this one = none).
    picked: []const u8 = build_info.version,
    ver_open: bool = false,
    ver_shown: ?[*]const u8 = null,
    /// The Settings page's tab (the pause menu's, logic.tabOf).
    tab: logic.Tab = .display,
    /// Install: its tab (picked again when the build's state changes); the
    /// path fields shown; the state last drawn.
    inst_tab: InstallTab = .build,
    type_paths: bool = false,
    inst_shown: ?InstallState = null,
    /// The question open (quit, or uninstall the game); Yes was picked to quit.
    confirm: enum { none, quit, uninstall } = .none,
    /// Install, done: the folder's actions shown (Open folder, Build again, Uninstall).
    manage: bool = false,
    remover: ?std.Thread = null,
    quit: bool = false,
    swallow: bool = false, // this batch of commands bound a key or pad button: the rest (its click, Back, page step) are that press
    /// A pad was seen: the first one focuses the page, as there is no pointer.
    pad_seen: bool = false,
    /// Where the focus goes after the next draw (a page it shows may just have
    /// appeared): ui_focus_in's element and force.
    focus: ?struct { id: [24:0]u8, force: bool } = null,
    /// settings.ini as last read, and what the page shows of it.
    ini: []u8 = &.{},
    ini_arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator),
    saves_arena: std.heap.ArenaAllocator = .init(std.heap.page_allocator),

    /// At startup: the last disc image that checked out, else the first .iso
    /// beside the exe. Picking it again would only repeat what we know.
    fn findIso(u: *Ui, exe_dir: []const u8) void {
        var buf: [1024]u8 = undefined;
        if (Io.Dir.cwd().readFile(u.io, remembered, &buf)) |last| {
            _ = std.fmt.bufPrintSentinel(&iso_buf, "{s}", .{last}, 0) catch {};
            u.checkIso();
            if (u.usable()) return;
        } else |_| {}
        @memset(&iso_buf, 0);
        u.disc = .none;
        var dir = Io.Dir.cwd().openDir(u.io, exe_dir, .{ .iterate = true }) catch return;
        defer dir.close(u.io);
        var it = dir.iterate();
        while (it.next(u.io) catch null) |e| {
            if ((e.kind != .file and e.kind != .sym_link) or !std.ascii.endsWithIgnoreCase(e.name, ".iso")) continue;
            _ = std.fmt.bufPrintSentinel(&iso_buf, os("{s}\\{s}"), .{ exe_dir, e.name }, 0) catch continue;
            u.checkIso();
            if (u.usable()) return;
        }
        @memset(&iso_buf, 0);
        u.disc = .none;
    }

    fn checkIso(u: *Ui) void {
        const path = std.mem.sliceTo(&iso_buf, 0);
        if (path.len == 0) {
            u.disc = .none;
            return;
        }
        var arena: std.heap.ArenaAllocator = .init(u.gpa);
        defer arena.deinit();
        const data = readXbe(u.io, arena.allocator(), path) catch {
            u.disc = .unreadable;
            return;
        };
        u.disc = .{ .read = logic.checkXbe(data) };
        if (u.usable()) Io.Dir.cwd().writeFile(u.io, .{ .sub_path = remembered, .data = path }) catch {};
    }

    /// Otogi (USA): the build may start (with a warning for an unknown dump).
    fn usable(u: *Ui) bool {
        return u.disc == .read and u.disc.read != .wrong_game;
    }

    fn start(u: *Ui) void {
        armBuild();
        u.log.clearRetainingCapacity();
        u.log_off = 0;
        u.thread = std.Thread.spawn(.{}, worker, .{ u.io, u.gpa }) catch blk: {
            running.store(false, .release);
            break :blk null;
        };
    }

    fn focusLater(u: *Ui, comptime f: []const u8, args: anytype, force: bool) void {
        u.focus = .{ .id = @splat(0), .force = force };
        _ = std.fmt.bufPrint(&u.focus.?.id, f, args) catch {};
    }

    fn say(u: *Ui, msg: [:0]const u8) void {
        u.toast = msg;
        u.toast_at = GetTickCount64();
    }

    /// What the disk says: built, extracted, free space, settings.
    fn refresh(u: *Ui) void {
        u.refreshed_at = GetTickCount64();
        u.built = hasFile(u.io, game_exe);
        u.extracted = hasStamp(u.io, "extract");
        u.free_gb = freeGb();
        u.loadSettings();
        u.loadSaves();
        if (u.page == .help) u.loadHelpLog();
    }

    fn handle(u: *Ui, cmd: []const u8, val: []const u8) void {
        const busy = running.load(.acquire);
        const eql = std.mem.eql;
        var step_buf: [16]u8 = undefined;
        const forward = !eql(u8, val, "-1");
        if (u.swallow) return; // the key or pad button just bound to a control, not a click
        if (eql(u8, cmd, "page") or eql(u8, cmd, "tab") or eql(u8, cmd, "page-step")) logic.capture(""); // a row waiting for a key stops waiting
        if (eql(u8, cmd, "page")) {
            u.page = std.meta.stringToEnum(Page, val) orelse return;
            if (u.page == .settings or u.page == .saves or u.page == .help) u.refresh();
            u.focusLater("page-{t}", .{u.page}, false); // A on the list: into the page; a click leaves the focus
        } else if (eql(u8, cmd, "page-step")) {
            // LB / RB: in Settings, its tabs, as in the pause menu; else the pages.
            if (u.page == .settings and ui_focus_within("page-settings")) {
                u.tab = cycle(logic.Tab, u.tab, forward);
                u.loadSettings();
                return u.focusLater("settings-list", .{}, true);
            }
            if (u.page == .install and ui_focus_within("page-install")) {
                var t = cycle(InstallTab, u.instTab(busy), forward);
                if (t == .status and u.installState(busy) == .setup) t = cycle(InstallTab, t, forward);
                u.inst_tab = t;
                return u.focusLater("page-install", .{}, true);
            }
            const in_list = ui_focus_within("sidebar");
            u.page = cycle(Page, u.page, forward);
            if (in_list) u.focusLater("nav-{t}", .{u.page}, true) else u.focusLater("page-{t}", .{u.page}, true);
        } else if (eql(u8, cmd, "tab")) {
            u.tab = std.meta.stringToEnum(logic.Tab, val) orelse return;
            u.loadSettings();
        } else if (eql(u8, cmd, "back")) {
            // B / Esc: up one level, as in the pause menu. From the list: the quit question.
            if (logic.capturing.len != 0) { // first, a row waiting for a key stops waiting
                logic.capture("");
                return u.loadSettings();
            }
            if (u.confirm != .none) {
                const was = u.confirm;
                u.confirm = .none;
                ui_class("confirm", "hidden", true);
                return if (was == .quit) u.focusLater("nav-quit", .{}, true) else u.focusLater("b-uninstall", .{}, true);
            }
            if (u.ver_open) return u.handle("ver-menu", "");
            if (ui_focus_within("content")) return u.focusLater("nav-{t}", .{u.page}, true);
            u.handle("quit-ask", "");
        } else if (eql(u8, cmd, "quit-ask")) {
            u.confirm = .quit;
            ui_class("confirm", "hidden", false);
            set("ask", "Quit the launcher?{s}", .{if (busy) "<span class=\"small bad\">The game is still building: quitting stops the build. Try again later picks up where it stopped.</span>" else ""});
            set("b-yes", "Yes, quit", .{});
            u.focusLater("b-no", .{}, true);
        } else if (eql(u8, cmd, "uninstall-ask") and !busy and !removing.load(.acquire)) {
            u.confirm = .uninstall;
            ui_class("confirm", "hidden", false);
            set("ask", "Uninstall Otogi?<span class=\"small\">Removes the game and its build files from the install folder. Your saves and settings stay. Installing again needs your disc.</span>", .{});
            set("b-yes", "Yes, uninstall", .{});
            u.focusLater("b-no", .{}, true);
        } else if (eql(u8, cmd, "yes")) {
            if (u.confirm == .uninstall) {
                u.confirm = .none;
                ui_class("confirm", "hidden", true);
                removing.store(true, .release);
                u.remover = std.Thread.spawn(.{}, removeGame, .{u.io}) catch blk: {
                    removing.store(false, .release);
                    break :blk null;
                };
                return u.focusLater("page-install", .{}, true);
            }
            if (busy) stopBuild();
            u.quit = true;
        } else if (eql(u8, cmd, "manage")) {
            u.manage = !u.manage;
            u.focusLater("build-result", .{}, false);
        } else if (eql(u8, cmd, "play-main")) {
            if (u.built and !busy) u.play() else {
                u.page = .install;
                u.focusLater("page-install", .{}, false);
            }
        } else if (eql(u8, cmd, "iso") and !busy) {
            _ = std.fmt.bufPrintSentinel(&iso_buf, "{s}", .{val}, 0) catch return;
            u.checkIso();
        } else if (eql(u8, cmd, "pick-iso") and !busy) {
            if (win_pick_iso(&iso_buf, iso_buf.len)) u.checkIso();
        } else if (eql(u8, cmd, "out") and !busy) {
            _ = std.fmt.bufPrintSentinel(&out_buf, "{s}", .{val}, 0) catch return;
            u.refresh();
        } else if (eql(u8, cmd, "pick-out") and !busy) {
            var pick: [1024:0]u8 = @splat(0);
            if (win_pick_folder(&pick, pick.len)) _ = std.fmt.bufPrintSentinel(&out_buf, os("{s}\\Otogi"), .{std.mem.sliceTo(&pick, 0)}, 0) catch {};
            u.refresh();
        } else if (eql(u8, cmd, "build")) {
            if (!busy and !removing.load(.acquire) and (u.usable() or u.extracted)) u.start();
        } else if (eql(u8, cmd, "stop") and busy) {
            // Twice within 3 s: a stray press does not throw away a long compile.
            const now = GetTickCount64();
            if (now - cancel_armed_at < 3000) stopBuild() else cancel_armed_at = now;
        } else if (eql(u8, cmd, "itab")) {
            u.inst_tab = std.meta.stringToEnum(InstallTab, val) orelse return;
            u.focusLater("page-install", .{}, false);
        } else if (eql(u8, cmd, "type-paths")) {
            u.type_paths = !u.type_paths;
        } else if (eql(u8, cmd, "copy-log")) {
            _ = u.copyLog("setup.log");
            u.copied_at = GetTickCount64();
        } else if (eql(u8, cmd, "log-pick")) {
            u.help_log = if (eql(u8, val, "build")) .build else .game;
            u.loadHelpLog();
        } else if (eql(u8, cmd, "log-copy")) {
            u.say(if (u.copyLog(u.helpLogName())) "Log copied." else "There is no log to copy yet.");
        } else if (eql(u8, cmd, "log-open")) {
            var p: [1100:0]u8 = undefined;
            win_open(z(&p, os("{s}\\{s}"), .{ std.mem.sliceTo(&out_buf, 0), u.helpLogName() }));
        } else if (eql(u8, cmd, "report")) {
            // From a failed build: its log; from Help: the log on show.
            u.report(if (eql(u8, val, "build")) "setup.log" else u.helpLogName());
        } else if (eql(u8, cmd, "url") and std.mem.startsWith(u8, val, "https://github.com/")) {
            var p: [300:0]u8 = undefined;
            win_open(z(&p, "{s}", .{val}));
        } else if (eql(u8, cmd, "open-log")) {
            openOut("setup.log");
        } else if (eql(u8, cmd, "open-out")) {
            openOut("");
        } else if (eql(u8, cmd, "open-settings")) {
            openOut("settings.ini");
        } else if (logic.formCommand(u.entries(), cmd, val, &step_buf)) |kv| {
            if (eql(u8, cmd, "set:resolution")) u.res_custom = false;
            var swap_buf: [32]u8 = undefined;
            const other = logic.swapped(u.entries(), kv[0], kv[1], &swap_buf);
            u.setSetting(kv[0], kv[1]);
            if (other) |o| u.setSetting(o[0], o[1]); // the control that had it takes the old one
        } else if (std.mem.startsWith(u8, cmd, "bind:")) {
            logic.capture(logic.bindKey(u.entries(), cmd[5..]));
            u.loadSettings();
        } else if (eql(u8, cmd, "reset-controls")) {
            u.resetControls(std.meta.stringToEnum(logic.Tab, val) orelse return);
        } else if (eql(u8, cmd, "key-sc") or eql(u8, cmd, "key-vk") or eql(u8, cmd, "pad-slot")) {
            // From window.cpp / window_sdl.cpp: a key (SDL scancode, Windows key code)
            // or a pad slot (logic.pad_slots) newly pressed, whatever the page.
            if (logic.capturing.len == 0) return;
            const n = std.fmt.parseInt(u32, val, 10) catch return;
            const c: logic.Caught = if (eql(u8, cmd, "key-sc")) .{ .scancode = n } else if (eql(u8, cmd, "key-vk")) .{ .vk = n } else .{ .slot = n };
            const name = logic.caught(c) orelse {
                const esc_key = (c == .vk and n == 0x1B) or (c == .scancode and n == 41); // Esc cancels: "back" follows
                if (c != .slot and !esc_key and std.mem.startsWith(u8, logic.capturing, "key_")) u.say("That key cannot be used.");
                return;
            };
            var row: [32]u8 = undefined;
            const key = row[0..logic.capturing.len];
            @memcpy(key, logic.capturing);
            logic.capture("");
            var swap_buf: [32]u8 = undefined;
            const other = logic.swapped(u.entries(), key, name, &swap_buf);
            u.setSetting(key, name);
            if (other) |o| u.setSetting(o[0], o[1]);
            u.swallow = true;
        } else if (eql(u8, cmd, "res-custom")) {
            u.res_custom = true;
            u.loadSettings();
        } else if (eql(u8, cmd, "open-saves")) {
            var p: [600:0]u8 = undefined;
            win_open(z(&p, "{s}", .{saveDir(&p)}));
        } else if (eql(u8, cmd, "backup-saves")) {
            u.backupSaves();
        } else if (eql(u8, cmd, "ver-menu")) {
            u.ver_open = !u.ver_open;
            ui_class("ver-menu", "shown", u.ver_open);
        } else if (eql(u8, cmd, "pick-version")) {
            u.ver_open = false;
            ui_class("ver-menu", "shown", false);
            u.picked = if (release(val)) |r| std.mem.trimStart(u8, r.tag_name, "v") else build_info.version;
        } else if (eql(u8, cmd, "update")) {
            if (busy) return u.say("Wait for the build to finish first.");
            if (news.update.load(.acquire) == .downloading) return; // only this thread starts one
            // A version picked beside Play, else the newest.
            news.target = if (val.len != 0) release(val) else news.latest;
            if (news.target == null) return;
            if (news.update_thread) |t| t.join(); // the last try, finished
            update_err[0] = 0;
            news.update.store(.downloading, .release);
            news.update_thread = std.Thread.spawn(.{}, downloadUpdate, .{ u.io, u.gpa }) catch null;
        }
    }

    // ── Drawing: every frame sets what each element shows; unchanged costs nothing.
    fn draw(u: *Ui) void {
        const now = GetTickCount64();
        if (now - u.refreshed_at > 1000) u.refresh();
        const busy = running.load(.acquire);
        var b: [2048]u8 = undefined;

        if (u.shown_page != u.page) {
            u.shown_page = u.page;
            inline for (comptime std.meta.fieldNames(Page)) |f| {
                ui_class("nav-" ++ f, "on", u.page == @field(Page, f));
                ui_class("page-" ++ f, "shown", u.page == @field(Page, f));
            }
        }
        set("title-ver", "{s}", .{"v" ++ build_info.version});
        set("foot-ver", "{s}", .{version});
        set("foot-gpu", "{f}", .{esc(std.mem.span(win_gpu_name()))});
        ui_class("toast", "shown", now - u.toast_at < 2500 and u.toast.len != 0);
        if (u.toast.len != 0) set("toast", "{s}", .{u.toast});

        // Play
        ui_class("play-btn", "busy", busy);
        set("play-btn", "{s}", .{if (busy) "BUILDING" else if (u.built) "PLAY" else "INSTALL"});
        var eta: [32]u8 = undefined;
        const update = news.update.load(.acquire);
        if (busy)
            set("play-status", "Building: <strong>{s}</strong>, {s} left", .{ steps[@min(step_at.load(.acquire), steps.len - 1)], approx(&eta, secsLeft()) })
        else if (update == .downloading)
            set("play-status", "Downloading the update...", .{})
        else if (update == .failed)
            set("play-status", "<span class=\"bad\">{f}</span>", .{esc(updateError())})
        else if (!std.mem.eql(u8, u.picked, build_info.version))
            set("play-status", "Rebuilds in about 8 minutes. Saves stay.", .{})
        else if (u.built)
            set("play-status", "<strong>Ready</strong> &#x2014; {s}", .{"v" ++ build_info.version})
        else
            set("play-status", "Not installed yet. <strong>Install</strong> builds it from your disc.", .{});

        u.drawInstall(busy, &b);
        u.drawNews();
        u.drawVersions(update);
        u.drawHints();
        if (u.focus) |*f| ui_focus_in(&f.id, f.force);
        u.focus = null;
    }

    /// The pause menu's button hints along the bottom, while a pad is in. The
    /// first pad focuses the page: there is no pointer to start from.
    fn drawHints(u: *Ui) void {
        const pad = win_pad();
        ui_class("hints", "hidden", !pad);
        if (!pad) return;
        if (!u.pad_seen and !ui_focus_within("main")) u.focusLater("page-{t}", .{u.page}, true);
        u.pad_seen = true;
        const k = "<span class=\"hint\"><span class=\"key\">";
        const in_page = ui_focus_within("content");
        set("hints", k ++ "A</span>{s}</span>" ++ k ++ "B</span>{s}</span>{s}{s}", .{
            if (u.confirm != .none or in_page) "Select" else "Open",
            if (u.confirm != .none or in_page) "Back" else "Quit",
            if (u.confirm != .none) "" else if (in_page and (u.page == .settings or u.page == .install)) k ++ "LB</span><span class=\"key\">RB</span>Tabs</span>" else k ++ "LB</span><span class=\"key\">RB</span>Pages</span>",
            if (ui_can_scroll()) k ++ "RS</span>Scroll</span>" else "", // the right stick: the log or page around the focus
        });
    }

    /// The build's state, which the Status tab shows, with only what it needs:
    /// setup (nothing built: no Status tab), building (the step, time left,
    /// Stop), done (installed: go to Play; the folder's actions behind Manage) or
    /// failed (why, Try again, Report, and the log).
    fn installState(u: *Ui, busy: bool) InstallState {
        if (busy) return .building;
        if (removing.load(.acquire)) return .done;
        if (result == .failed) return .failed;
        return if (result == .ok or u.built) .done else .setup;
    }

    /// The tab shown: Status has nothing to show before a build.
    fn instTab(u: *Ui, busy: bool) InstallTab {
        return if (u.inst_tab == .status and u.installState(busy) == .setup) .build else u.inst_tab;
    }

    fn drawInstall(u: *Ui, busy: bool, b: []u8) void {
        const now = GetTickCount64();
        const st = u.installState(busy);
        if (st != u.inst_shown) { // a build started, ended or was uninstalled: show its state
            u.inst_tab = if (st == .setup) .build else .status;
            if (u.inst_shown != null and u.page == .install) u.focusLater("page-install", .{}, false);
            u.inst_shown = st;
        }
        const tab = u.instTab(busy);
        inline for (.{ "setup", "building", "done", "failed" }) |s| ui_class("page-install", s, st == @field(InstallState, s));
        inline for (.{ "status", "build", "log" }) |t| {
            ui_class("page-install", "t-" ++ t, tab == @field(InstallTab, t));
            ui_class("itab-" ++ t, "on", tab == @field(InstallTab, t));
        }
        ui_class("itab-status", "hidden", st == .setup);
        ui_class("page-install", "typing", u.type_paths);
        var eta: [32]u8 = undefined;
        set("inst-title", "{s}", .{switch (st) {
            .setup => "Install",
            .building => "Building Otogi",
            .done => "Otogi is installed",
            .failed => "The build stopped",
        }});
        set("inst-lede", "{s}", .{switch (st) {
            .setup => "Builds Otogi for this PC from your own disc. Choose the disc image; the rest is automatic.",
            .building => "You can use the rest of the launcher meanwhile. Closing it stops the build.",
            .done => "Go to <strong>Play</strong> to start the game.",
            .failed => "Nothing is lost: Try again keeps every finished step.",
        }});

        // Setup: the disc's name and state, big; the folder, one quiet line.
        ui_value("iso", &iso_buf);
        ui_value("out", &out_buf);
        const iso = std.mem.sliceTo(&iso_buf, 0);
        set("iso-name", "{f}", .{esc(if (iso.len != 0) std.fs.path.basename(iso) else if (u.extracted) "Already extracted" else "None chosen")});
        const look: []const u8 = switch (u.disc) {
            .none => if (u.extracted) "ok" else "",
            .unreadable => "bad",
            .read => |x| switch (x) {
                .match, .media_patched => "ok",
                .other_dump => "warn",
                .wrong_game => "bad",
            },
        };
        inline for (.{ "ok", "warn", "bad" }) |c| ui_class("disc-card", c, std.mem.eql(u8, look, c));
        set("disc-icon", "{s}", .{if (std.mem.eql(u8, look, "bad")) "&#xE783;" else if (look.len != 0) "&#xE73E;" else ""});
        set("iso-btn", "{s}", .{if (iso.len == 0 and !u.extracted) "Choose&#x2026;" else "Change&#x2026;"});
        ui_class("iso-btn", "primary", iso.len == 0 and !u.extracted);
        set("iso-status", "{s}", .{switch (u.disc) {
            .none => if (u.extracted) "<span class=\"muted\">The disc is not needed again.</span>" else "<span class=\"muted\">An .iso of your Otogi: Myth of Demons (USA) disc, or the default.xbe in a folder of its files.</span>",
            .unreadable => "<span class=\"bad\">Not an Xbox game. Choose an .iso (redump or XISO), or the default.xbe in a folder of the disc's files.</span>",
            .read => |x| switch (x) {
                .match => "<span class=\"good\">Otogi (USA), verified</span>",
                .media_patched => "<span class=\"good\">Otogi (USA), verified. Its XISO media patch is undone in the build.</span>",
                .other_dump => "<span class=\"gold\">Otogi (USA), but not the known good dump: it was modified or misread. It usually builds and plays fine; if not, try a fresh dump.</span>",
                .wrong_game => "<span class=\"bad\">Not Otogi: Myth of Demons (USA). Other games and the Japanese release are not supported.</span>",
            },
        }});
        set("out-path", "{f}", .{esc(std.mem.sliceTo(&out_buf, 0))});
        // Free space and RAM only when they are a problem.
        const short = if (u.free_gb) |f| f < need_gb else false;
        if (short) set("out-status", "<span class=\"bad\">{d} GB free on this drive; {d} GB needed.</span>", .{ u.free_gb.?, need_gb })
        else if (ram_gb != 0 and ram_gb < 16) set("out-status", "<span class=\"gold\">Under 16 GB of RAM: the compile takes longer.</span>", .{})
        else set("out-status", "", .{});
        const can = (u.usable() or u.extracted) and st != .building;
        ui_class("build", "off", !can);
        set("build", "{s}", .{if (st == .building) "BUILDING&#x2026;" else if (!can) "CHOOSE YOUR DISC IMAGE FIRST" else if (u.built) "BUILD AGAIN" else "BUILD THE GAME"});
        set("eta", "{s}", .{if (can) std.fmt.bufPrint(b, "Takes {s}.", .{approx(&eta, estimateFromStamps(u.io))}) catch "" else ""});
        set("type-btn", "{s}", .{if (u.type_paths) "Hide the paths" else "Type the paths instead"});

        // Building, done, failed: the step in words, the bar filled by time (the compile is most of it).
        const at = step_at.load(.acquire);
        var total: f32 = 0;
        for (step_left) |v| total += v;
        const frac: f32 = if (result == .ok) 1 else if (total == 0) 0 else std.math.clamp(1 - secsLeft() / total, 0, 1);
        attr("progress", "value", "{d:.3}", .{frac});
        const secs = ((if (busy) now else finished_ms) -| started_ms) / 1000;
        switch (st) {
            .building => set("progress-label", "{s}<span class=\"small\">{d}:{d:0>2} so far, {s} left</span>", .{ steps[@min(at, steps.len - 1)], secs / 60, secs % 60, approx(&eta, secsLeft()) }),
            .failed => set("progress-label", "Stopped at: {s}<span class=\"small\">after {d}:{d:0>2}</span>", .{ steps[@min(at, steps.len - 1)], secs / 60, secs % 60 }),
            .done => set("progress-label", "{s}<span class=\"small\">{f}</span>", .{ if (removing.load(.acquire)) "Uninstalling&#x2026;" else "Installed", esc(std.mem.sliceTo(&out_buf, 0)) }),
            .setup => {},
        }
        var w: std.Io.Writer = .fixed(b);
        for (steps, 0..) |s, i| {
            const state = if (result == .ok or i < at) "done" else if (i == at) (if (result == .failed) "failed" else "now") else "";
            w.print("<div class=\"step {s}\"><div class=\"dot\"/><span class=\"label\">{s}</span></div>", .{ state, s }) catch break;
        }
        w.writeByte(0) catch {};
        setRml("steps", @ptrCast(w.buffered().ptr));
        switch (st) {
            .done => if (removing.load(.acquire))
                set("build-result", "", .{})
            else if (u.manage)
                set("build-result", "<div class=\"row actions\"><div class=\"btn\" onclick=\"open-out\">Open folder</div><div class=\"btn\" onclick=\"itab\" value=\"build\">Build again&#x2026;</div><div class=\"btn danger\" id=\"b-uninstall\" onclick=\"uninstall-ask\">Uninstall&#x2026;</div><div class=\"grow\"/><div class=\"link\" onclick=\"manage\">Hide</div></div>", .{})
            else
                set("build-result", "<div class=\"row actions\"><div class=\"link\" onclick=\"manage\">Manage the install&#x2026;</div></div>", .{}),
            .failed => set("build-result", "<div class=\"gap\"/><p class=\"bad\">{f}</p><div class=\"row actions\"><div class=\"btn primary\" onclick=\"build\">Try again</div><div class=\"btn\" onclick=\"report\" value=\"build\">Report on GitHub</div><div class=\"grow\"/><div class=\"link\" onclick=\"itab\" value=\"build\">Change the disc or folder</div></div>", .{esc(std.mem.sliceTo(&fail_msg, 0))}),
            else => set("build-result", "", .{}),
        }
        const armed = busy and now - cancel_armed_at < 3000;
        set("stop", "{s}", .{if (busy and cancel.load(.acquire)) "Stopping&#x2026;" else if (armed) "Press again to stop" else "Stop the build"});

        set("copied", "{s}", .{if (now - u.copied_at < 2000 and u.copied_at != 0) "<span class=\"good\">Copied. Paste it into your report.</span>" else "Send this with any problem report."});
        set("sysline", "launcher {s} &#x2014; {f}", .{ version, esc(std.mem.span(win_gpu_name())) });
    }

    fn drawLog(u: *Ui) void {
        showLog(u.gpa, "log", u.log.items, "Nothing yet. The log fills in once you build.");
    }

    /// A whole log (setup.log, otogi.log) to the clipboard: the views keep only
    /// its tail. False if there is none.
    fn copyLog(u: *Ui, name: []const u8) bool {
        var p: [1100]u8 = undefined;
        const path = std.fmt.bufPrint(&p, os("{s}\\{s}"), .{ std.mem.sliceTo(&out_buf, 0), name }) catch return false;
        const text =Io.Dir.cwd().readFileAllocOptions(u.io, path, u.gpa, .limited(64 << 20), .of(u8), 0) catch return false;
        defer u.gpa.free(text);
        ui_clipboard(text.ptr);
        return true;
    }

    // ── Help & logs ─────────────────────────────────────────────────────────
    fn helpLogName(u: *Ui) []const u8 {
        return if (u.help_log == .game) "otogi.log" else "setup.log";
    }

    /// The picked log's tail, followed live: refresh() calls this each second.
    fn loadHelpLog(u: *Ui) void {
        ui_class("log-game", "on", u.help_log == .game);
        ui_class("log-build", "on", u.help_log == .build);
        var p: [1100]u8 = undefined;
        const path = std.fmt.bufPrint(&p, os("{s}\\{s}"), .{ std.mem.sliceTo(&out_buf, 0), u.helpLogName() }) catch return;
        set("help-log-path", "{f}", .{esc(path)});
        const f = Io.Dir.cwd().openFile(u.io, path, .{}) catch {
            set("help-log-info", "", .{});
            return showLog(u.gpa, "help-log", "", if (u.help_log == .game) "No game log yet. otogi.log is written each time the game runs (unless log = 0 in Settings)." else "No build log yet. setup.log is written when you build the game.");
        };
        defer f.close(u.io);
        const st = f.stat(u.io) catch return;
        const keep = 96 * 1024; // ponytail: the tail only; Copy and Open file have it all
        const buf = u.gpa.alloc(u8, @min(st.size, keep)) catch return;
        defer u.gpa.free(buf);
        const got = f.readPositionalAll(u.io, buf, st.size - buf.len) catch return;
        var d: [16]u8 = undefined;
        set("help-log-info", "{d} KB, last written {s} (UTC)", .{ (st.size + 1023) / 1024, dateTime(&d, st.mtime.nanoseconds) });
        showLog(u.gpa, "help-log", buf[0..got], "The log is empty.");
    }

    /// A new GitHub issue on the matching form (.github/ISSUE_TEMPLATE, fields
    /// by id) with the version and this PC filled in, and the log on the
    /// clipboard to paste into it (a URL cannot carry a file).
    fn report(u: *Ui, log: []const u8) void {
        const copied = u.copyLog(log);
        var m: [400]u8 = undefined;
        var url: [6144:0]u8 = undefined;
        var w: std.Io.Writer = .fixed(&url);
        const build = std.mem.eql(u8, log, "setup.log");
        w.writeAll(if (build) issues_url ++ "/new?template=setup.yml&version=" else issues_url ++ "/new?template=bug.yml&version=") catch return;
        logic.urlEncode(&w, version) catch return;
        if (!build) {
            w.writeAll("&pc=") catch return;
            logic.urlEncode(&w, machine(&m)) catch return;
        }
        w.writeByte(0) catch return;
        win_open(@ptrCast(w.buffered().ptr));
        u.say(if (copied) "Log copied. Paste it into the issue that just opened." else "Opened a new issue on GitHub.");
    }

    /// Show the tail of <out>\setup.log (ours and the tools' output).
    fn tailLog(u: *Ui) void {
        var path: [1100]u8 = undefined;
        const p = std.fmt.bufPrint(&path, os("{s}\\setup.log"), .{std.mem.sliceTo(&out_buf, 0)}) catch return;
        const f = Io.Dir.cwd().openFile(u.io, p, .{}) catch return u.drawLog();
        defer f.close(u.io);
        var buf: [64 * 1024]u8 = undefined;
        const got = f.readPositionalAll(u.io, &buf, u.log_off) catch return;
        u.log_off += got;
        u.log.appendSlice(u.gpa, buf[0..got]) catch return;
        const keep = 128 * 1024; // ponytail: tail only; the file has everything
        if (u.log.items.len > keep) {
            const cut = std.mem.indexOfScalarPos(u8, u.log.items, u.log.items.len - keep, '\n') orelse u.log.items.len - keep;
            u.log.replaceRangeAssumeCapacity(0, cut + 1, &.{});
        }
        if (got != 0 or u.log.items.len == 0) u.drawLog();
    }

    // ── Settings: settings.ini as a form, saved on every change ─────────────
    fn entries(u: *Ui) []logic.Entry {
        return logic.entries(u.ini_arena.allocator(), u.ini) catch &.{};
    }

    fn loadSettings(u: *Ui) void {
        _ = u.ini_arena.reset(.retain_capacity);
        const a = u.ini_arena.allocator();
        var p: [1100]u8 = undefined;
        const path = std.fmt.bufPrint(&p, os("{s}\\settings.ini"), .{std.mem.sliceTo(&out_buf, 0)}) catch return;
        set("settings-path", "{f}", .{esc(path)});
        u.ini = Io.Dir.cwd().readFileAlloc(u.io, path, a, .limited(64 * 1024)) catch {
            u.ini = &.{};
            set("settings-list", "<div class=\"gap\"/><p class=\"muted\">settings.ini comes with the game. Install it first.</p>", .{});
            set("tile-settings-title", "Not installed", .{});
            set("tile-settings-text", "Settings appear once the game is built.", .{});
            return;
        };
        const es = u.entries();
        // The tab's rows. The form's shape (keys and choices) is set once; values
        // go on by id, so a click keeps the controller's focus where it is.
        const rows = logic.tabRows(a, es, u.tab) catch return;
        inline for (comptime std.meta.fieldNames(logic.Tab)) |t| ui_class("tab-" ++ t, "on", u.tab == @field(logic.Tab, t));
        var out: std.Io.Writer.Allocating = .init(a);
        logic.formRml(&out.writer, rows, modes[0..modes_len], false) catch return;
        out.writer.writeByte(0) catch return;
        setRml("settings-list", @ptrCast(out.written().ptr));
        logic.formValues(rows, modes[0..modes_len], u.res_custom);

        var v: [600]u8 = undefined;
        var sum: std.Io.Writer = .fixed(&v);
        for (es) |e| {
            const k = knownSetting(e.key) orelse continue;
            if (k.summary) for (k.opts) |o| if (std.mem.eql(u8, o.v, e.value)) sum.print("{s}{s}", .{ if (sum.end == 0) "" else " &#x00B7; ", o.label }) catch {};
        }
        set("tile-settings-title", "Display", .{});
        set("tile-settings-text", "{s}", .{sum.buffered()});
    }

    fn setSetting(u: *Ui, key: []const u8, value: []const u8) void {
        if (u.ini.len == 0) return u.say("Install the game first: settings.ini comes with it.");
        const new = logic.withValue(u.gpa, u.ini, key, value) catch return;
        defer u.gpa.free(new);
        var p: [1100]u8 = undefined;
        const path = std.fmt.bufPrint(&p, os("{s}\\settings.ini"), .{std.mem.sliceTo(&out_buf, 0)}) catch return;
        Io.Dir.cwd().writeFile(u.io, .{ .sub_path = path, .data = new }) catch return u.say("Could not write settings.ini.");
        u.loadSettings();
        u.say("Saved. Takes effect the next time the game starts.");
    }

    fn resetControls(u: *Ui, tab: logic.Tab) void {
        if (u.ini.len == 0) return u.say("Install the game first: settings.ini comes with it.");
        const new = logic.withControlDefaults(u.gpa, u.ini, tab) catch return;
        defer u.gpa.free(new);
        var p: [1100]u8 = undefined;
        const path = std.fmt.bufPrint(&p, os("{s}\\settings.ini"), .{std.mem.sliceTo(&out_buf, 0)}) catch return;
        Io.Dir.cwd().writeFile(u.io, .{ .sub_path = path, .data = new }) catch return u.say("Could not write settings.ini.");
        u.loadSettings();
        u.say(if (tab == .controller) "Controller buttons are back to their defaults." else "Keys and mouse buttons are back to their defaults.");
    }

    // ── Saves: the game's memory unit, %LOCALAPPDATA%\Otogi (src/main.zig) ──
    fn loadSaves(u: *Ui) void {
        _ = u.saves_arena.reset(.retain_capacity);
        const a = u.saves_arena.allocator();
        var p: [600:0]u8 = undefined;
        const root = saveDir(&p);
        set("saves-path", "{f}", .{esc(root)});
        const Save = struct { name: []const u8, game: bool, mtime: i96, size: u64 };
        var saves: std.ArrayList(Save) = .empty;
        const udata = std.fmt.allocPrint(a, os("{s}\\UDATA\\") ++ title_id, .{root}) catch return;
        if (Io.Dir.cwd().openDir(u.io, udata, .{ .iterate = true })) |d| {
            var dir = d;
            defer dir.close(u.io);
            var it = dir.iterate();
            while (it.next(u.io) catch null) |e| {
                if (e.kind != .directory) continue;
                var s: Save = .{ .name = e.name, .game = false, .mtime = 0, .size = 0 };
                s.name = a.dupe(u8, e.name) catch continue;
                var sub = dir.openDir(u.io, e.name, .{ .iterate = true }) catch continue;
                defer sub.close(u.io);
                var fi = sub.iterate();
                while (fi.next(u.io) catch null) |f| {
                    const st = sub.statFile(u.io, f.name, .{}) catch continue;
                    s.size += st.size;
                    s.mtime = @max(s.mtime, st.mtime.nanoseconds);
                    if (std.mem.eql(u8, f.name, "game.xsv")) s.game = true;
                    if (std.mem.eql(u8, f.name, "SaveMeta.xbx")) s.name = saveName(u.io, a, sub) orelse s.name;
                }
                saves.append(a, s) catch {};
            }
        } else |_| {}
        std.mem.sort(Save, saves.items, {}, struct {
            fn lt(_: void, x: Save, y: Save) bool {
                return x.mtime > y.mtime;
            }
        }.lt);
        var out: std.Io.Writer.Allocating = .init(a);
        const w = &out.writer;
        var games: usize = 0;
        for (saves.items) |s| {
            if (s.game) games += 1;
            var d: [16]u8 = undefined;
            w.print("<div class=\"save\"><span class=\"icon\">{s}</span><span class=\"name\">{f}</span><span class=\"meta\">{s}</span><span class=\"meta\">{s}</span><span class=\"meta\">{d} KB</span></div>", .{ if (s.game) "&#xE7FC;" else "&#xE707;", esc(s.name), if (s.game) "Game save" else "Stage data", date(&d, s.mtime), (s.size + 1023) / 1024 }) catch return;
        }
        if (saves.items.len == 0) w.writeAll("<p class=\"muted\">No saves yet. They appear here once you save in the game.</p>") catch return;
        w.writeByte(0) catch return;
        setRml("saves-list", @ptrCast(out.written().ptr));
        if (games == 0) {
            set("tile-saves-title", "No saves yet", .{});
            set("tile-saves-text", "Saved games appear here.", .{});
        } else {
            var d: [16]u8 = undefined;
            const last = for (saves.items) |s| (if (s.game) break s) else unreachable;
            set("tile-saves-title", "{d} saved game{s}", .{ games, if (games == 1) "" else "s" });
            set("tile-saves-text", "Last: {f}, {s}", .{ esc(last.name), date(&d, last.mtime) });
        }
    }

    /// The memory unit's saves (UDATA) copied to "Otogi saves <date>" in a picked folder.
    fn backupSaves(u: *Ui) void {
        var pick: [1024:0]u8 = @splat(0);
        if (!win_pick_folder(&pick, pick.len)) return;
        var p: [600:0]u8 = undefined;
        var src: [700]u8 = undefined;
        var dst: [1200]u8 = undefined;
        var d: [16]u8 = undefined;
        const from = std.fmt.bufPrint(&src, os("{s}\\UDATA"), .{saveDir(&p)}) catch return;
        const now: i96 = @intCast(std.Io.Clock.real.now(u.io).nanoseconds);
        const to = std.fmt.bufPrint(&dst, os("{s}\\Otogi saves {s}\\UDATA"), .{ std.mem.sliceTo(&pick, 0), date(&d, now) }) catch return;
        copyTree(u.io, u.gpa, from, to) catch return u.say("Back up failed: could not copy the saves.");
        win_open(z(&p, "{s}", .{std.fs.path.dirname(to).?}));
        u.say("Saves backed up.");
    }

    // ── What's new and updates ──────────────────────────────────────────────
    fn drawNews(u: *Ui) void {
        const update = news.update.load(.acquire);
        switch (update) {
            .downloading => set("update-btn", "Updating...", .{}),
            .failed => {
                set("update-btn", "Try again", .{});
                set("banner-text", "<span class=\"bad\">{f}</span>", .{esc(updateError())});
            },
            else => set("update-btn", "Update", .{}),
        }
        const state = news.state.load(.acquire);
        if (state == .fetching or u.news_shown) return;
        u.news_shown = true;
        if (state == .failed) {
            set("tile-news-title", "v{s}", .{build_info.version});
            set("tile-news-text", "Could not reach GitHub for updates.", .{});
            set("play-notes", "<h3>What's in v{s}</h3><p class=\"muted\">The release notes show here when GitHub can be reached.</p>", .{build_info.version});
            set("releases", "<div class=\"card\"><p class=\"muted\">Could not reach GitHub ({s}). The release notes and updates show here when it can.</p></div>", .{std.mem.sliceTo(&news.err, 0)});
            return;
        }
        var out: std.Io.Writer.Allocating = .init(u.gpa);
        defer out.deinit();
        const w = &out.writer;
        var shown: usize = 0;
        for (news.releases) |r| {
            if (r.draft or r.prerelease) continue;
            if (shown == 15) break;
            shown += 1;
            const tag = std.mem.trimStart(u8, r.tag_name, "v");
            const is_new = logic.newer(tag, build_info.version);
            const is_now = std.mem.eql(u8, tag, build_info.version);
            if (is_now) {
                var notes: std.Io.Writer.Allocating = .init(u.gpa);
                defer notes.deinit();
                notes.writer.print("<h3>What's in v{s}</h3><div class=\"when\">{f}</div>", .{ build_info.version, esc(if (r.published_at) |d| d[0..@min(10, d.len)] else "") }) catch {};
                logic.notesRml(&notes.writer, r.body orelse "") catch {};
                notes.writer.writeByte(0) catch {};
                setRml("play-notes", @ptrCast(notes.written().ptr));
            }
            w.print("<div class=\"card release\"><h3>v{f}{s}</h3><div class=\"when\">{f}</div>", .{ esc(tag), if (is_now) "<span class=\"tag now\">INSTALLED</span>" else if (is_new) "<span class=\"tag new\">NEW</span>" else "", esc(if (r.published_at) |d| d[0..@min(10, d.len)] else "") }) catch return;
            logic.notesRml(w, r.body orelse "") catch return;
            w.writeAll("</div>") catch return;
        }
        if (shown == 0) w.writeAll("<div class=\"card\"><p class=\"muted\">No releases yet.</p></div>") catch return;
        w.writeByte(0) catch return;
        setRml("releases", @ptrCast(out.written().ptr));

        if (news.latest) |l| {
            const tag = std.mem.trimStart(u8, l.tag_name, "v");
            ui_class("banner", "shown", true);
            ui_class("news-badge", "shown", true);
            set("banner-title", "v{f} is out", .{esc(tag)});
            set("banner-text", "You have v{s}. Update downloads the new launcher, then rebuilds the game from your disc (translate and compile again, about 8 minutes). Your saves and settings stay.", .{build_info.version});
            set("tile-news-title", "v{f} is out", .{esc(tag)});
            set("tile-news-text", "Update from here: no need to download anything yourself.", .{});
        } else {
            set("tile-news-title", "v{s}", .{build_info.version});
            set("tile-news-text", "{s}", .{no_update orelse "You have the latest version."});
        }
    }

    /// Beside Play: the version picker (every release that carries the
    /// launcher, and this one), and one small button to switch or update.
    fn drawVersions(u: *Ui, update: @TypeOf(news.update.raw)) void {
        if (!u.news_shown or news.state.load(.acquire) != .ok) return;
        if (u.picked.ptr != u.ver_shown) {
            u.ver_shown = u.picked.ptr;
            var out: std.Io.Writer.Allocating = .init(u.gpa);
            defer out.deinit();
            const w = &out.writer;
            var rows: usize = 0;
            for (news.releases) |r| {
                const tag = std.mem.trimStart(u8, r.tag_name, "v");
                if (r.draft or r.prerelease or rows == 10) continue;
                const now = std.mem.eql(u8, tag, build_info.version);
                if (!now and !hasLauncher(r)) continue; // before the launcher: nothing to switch to
                rows += 1;
                w.print("<div class=\"verrow{s}\" onclick=\"pick-version\" value=\"{f}\">v{f}{s}</div>", .{
                    if (std.mem.eql(u8, tag, u.picked)) " on" else "", esc(tag), esc(tag),
                    if (now) "<span class=\"tag now\">INSTALLED</span>" else if (logic.newer(tag, build_info.version)) "<span class=\"tag new\">NEW</span>" else "",
                }) catch return;
            }
            w.writeByte(0) catch return;
            setRml("ver-menu", @ptrCast(out.written().ptr));
            ui_class("ver", "hidden", rows < 2);
        }
        set("ver-btn", "v{f}<span class=\"icon\">&#xE70E;</span>", .{esc(u.picked)});
        // Switch to the picked one, or update to the newest.
        const to: ?[]const u8 = if (!std.mem.eql(u8, u.picked, build_info.version)) u.picked else if (news.latest) |l| std.mem.trimStart(u8, l.tag_name, "v") else null;
        ui_class("play-switch", "hidden", to == null);
        if (to) |t| {
            var b: [24:0]u8 = undefined;
            ui_attr("play-switch", "value", z(&b, "{s}", .{t}));
            switch (update) {
                .downloading => set("play-switch", "Downloading...", .{}),
                .failed => set("play-switch", "Try again", .{}),
                else => set("play-switch", "{s} v{f}", .{ if (logic.newer(t, build_info.version)) "Update to" else "Switch to", esc(t) }),
            }
        }
    }

    /// The game, from its folder (it reads game/ from there). Windows: as
    /// Explorer would open it.
    fn play(u: *Ui) void {
        if (windows) return openOut(game_exe);
        var p: [1100]u8 = undefined;
        const out = std.mem.sliceTo(&out_buf, 0);
        _ = std.process.spawn(u.io, .{ .argv = &.{std.fmt.bufPrint(&p, "{s}/" ++ game_exe, .{out}) catch return}, .cwd = .{ .path = out }, .stdin = .ignore, .stdout = .ignore, .stderr = .ignore }) catch
            u.say("Could not start the game.");
    }

    /// After a downloaded update: run the new launcher to rebuild, and quit.
    fn relaunch(u: *Ui) !void {
        var p: [1100]u8 = undefined;
        const n = try std.process.executablePath(u.io, &p);
        _ = try std.process.spawn(u.io, .{ .argv = &.{ p[0..n], "--rebuild", std.mem.sliceTo(&out_buf, 0) }, .stdin = .ignore, .stdout = .ignore, .stderr = .ignore });
    }
};

const knownSetting = logic.knownSetting;

/// The primary display's modes, 1280x720 and up, largest first ("1920x1080"):
/// the choices for the fullscreen resolution (the game sets it on that display).
var modes: [10][12:0]u8 = undefined;
var modes_len: usize = 0;
extern "user32" fn EnumDisplaySettingsW(device: ?[*:0]const u16, mode: u32, dm: *[220]u8) callconv(.winapi) i32;
extern fn win_modes(wh: *[256]c_int, max: c_int) c_int; // window_sdl.cpp

fn listModes() void {
    var all: [128][2]u32 = undefined;
    var n: usize = 0;
    var dm: [220]u8 = @splat(0); // DEVMODEW
    std.mem.writeInt(u16, dm[68..70], dm.len, .little); // dmSize
    var sdl: [256]c_int = undefined;
    const sdl_n: u32 = if (windows) 0 else @intCast(win_modes(&sdl, 128));
    var i: u32 = 0;
    while (if (windows) EnumDisplaySettingsW(null, i, &dm) != 0 else i < sdl_n) : (i += 1) {
        const wh: [2]u32 = if (windows)
            .{ std.mem.readInt(u32, dm[172..176], .little), std.mem.readInt(u32, dm[176..180], .little) } // dmPelsWidth, dmPelsHeight
        else
            .{ @intCast(sdl[2 * i]), @intCast(sdl[2 * i + 1]) };
        if (wh[0] < 1280 or wh[1] < 720 or n == all.len) continue;
        if (for (all[0..n]) |x| (if (x[0] == wh[0] and x[1] == wh[1]) break true) else false) continue; // one per refresh rate and depth
        all[n] = wh;
        n += 1;
    }
    std.mem.sort([2]u32, all[0..n], {}, struct {
        fn gt(_: void, a: [2]u32, b: [2]u32) bool {
            return @as(u64, a[0]) * a[1] > @as(u64, b[0]) * b[1];
        }
    }.gt);
    for (all[0..@min(n, modes.len)]) |wh| {
        _ = std.fmt.bufPrintSentinel(&modes[modes_len], "{d}x{d}", .{ wh[0], wh[1] }, 0) catch continue;
        modes_len += 1;
    }
}

const title_id = "46530002";

/// Where the game keeps its memory unit (src/main.zig): %LOCALAPPDATA%\Otogi,
/// on Linux $XDG_DATA_HOME/Otogi (~/.local/share/Otogi); a recomp launcher's folder first.
fn saveDir(buf: []u8) []const u8 {
    if (std.c.getenv("RECOMPLAUNCHER_DATA")) |d| return std.fmt.bufPrint(buf, os("{s}\\saves"), .{std.mem.span(d)}) catch ".";
    if (windows) return std.fmt.bufPrint(buf, "{s}\\Otogi", .{std.mem.span(std.c.getenv("LOCALAPPDATA") orelse ".")}) catch ".";
    if (std.c.getenv("XDG_DATA_HOME")) |x| return std.fmt.bufPrint(buf, "{s}/Otogi", .{std.mem.span(x)}) catch ".";
    return std.fmt.bufPrint(buf, "{s}/.local/share/Otogi", .{std.mem.span(std.c.getenv("HOME") orelse ".")}) catch ".";
}

/// SaveMeta.xbx is UTF-16 "Name=OTOGI01 LV02 00:02\r\n...".
fn saveName(io: Io, a: std.mem.Allocator, dir: Io.Dir) ?[]const u8 {
    var raw: [512]u8 align(2) = undefined;
    const got = dir.readFile(io, "SaveMeta.xbx", &raw) catch return null;
    const text = std.unicode.utf16LeToUtf8Alloc(a, std.mem.bytesAsSlice(u16, @as([]align(2) const u8, @alignCast(got[0 .. got.len & ~@as(usize, 1)])))) catch return null;
    const at = std.mem.indexOf(u8, text, "Name=") orelse return null;
    const name = text[at + 5 ..];
    return std.mem.trim(u8, name[0 .. std.mem.indexOfAny(u8, name, "\r\n") orelse name.len], " ");
}

/// The last 400 lines of `text`, escaped, into element `id` (a log view).
fn showLog(gpa: std.mem.Allocator, id: [*:0]const u8, log_text: []const u8, empty: [*:0]const u8) void {
    if (log_text.len == 0) return setRml(id, empty);
    var lines: usize = 0;
    var i = log_text.len;
    while (i > 0 and lines < 400) : (i -= 1) if (log_text[i - 1] == '\n') {
        lines += 1;
    };
    var out: std.Io.Writer.Allocating = .init(gpa);
    defer out.deinit();
    logic.escape(&out.writer, log_text[i..]) catch return;
    out.writer.writeByte(0) catch return;
    setRml(id, @ptrCast(out.written().ptr));
}

/// "2026-11-14 18:03" (UTC) from file-time nanoseconds.
fn dateTime(buf: []u8, ns: i96) []const u8 {
    var d: [16]u8 = undefined;
    const secs: u64 = @intCast(@max(0, @divFloor(ns, std.time.ns_per_s)));
    return std.fmt.bufPrint(buf, "{s} {d:0>2}:{d:0>2}", .{ date(&d, ns), secs / 3600 % 24, secs / 60 % 60 }) catch "";
}

/// "2026-11-14" (UTC) from file-time nanoseconds.
fn date(buf: []u8, ns: i96) []const u8 {
    const secs: u64 = @intCast(@max(0, @divFloor(ns, std.time.ns_per_s)));
    const day = (std.time.epoch.EpochSeconds{ .secs = secs }).getEpochDay();
    const yd = day.calculateYearDay();
    const md = yd.calculateMonthDay();
    return std.fmt.bufPrint(buf, "{d}-{d:0>2}-{d:0>2}", .{ yd.year, md.month.numeric(), md.day_index + 1 }) catch "";
}

fn copyTree(io: Io, gpa: std.mem.Allocator, from: []const u8, to: []const u8) !void {
    var src = try Io.Dir.cwd().openDir(io, from, .{ .iterate = true });
    defer src.close(io);
    var dst = try Io.Dir.cwd().createDirPathOpen(io, to, .{});
    defer dst.close(io);
    var walk = try src.walk(gpa);
    defer walk.deinit();
    while (try walk.next(io)) |e| switch (e.kind) {
        .directory => try dst.createDirPath(io, e.path),
        .file => try Io.Dir.copyFile(src, e.path, dst, e.path, io, .{}),
        else => {},
    };
}

fn hasFile(io: Io, name: []const u8) bool {
    var p: [1100]u8 = undefined;
    const path = std.fmt.bufPrint(&p, os("{s}\\{s}"), .{ std.mem.sliceTo(&out_buf, 0), name }) catch return false;
    return if (Io.Dir.cwd().access(io, path, .{})) |_| true else |_| false;
}

/// Uninstall: only what the build put in the install folder (build.zig's
/// install step, game\ and build\). The launcher, settings.ini, the logs and
/// the saves (not in this folder) stay. The exe goes first: if the game is
/// open it cannot, and nothing else is removed.
fn removeGame(io: Io) void {
    defer removing.store(false, .release);
    var d = Io.Dir.cwd().openDir(io, std.mem.sliceTo(&out_buf, 0), .{}) catch {
        remove_err = "Could not open the install folder.";
        return;
    };
    defer d.close(io);
    const files = if (windows) [_][]const u8{ game_exe, "otogi.pdb", "libEGL.dll", "libGLESv2.dll", "d3dcompiler_47.dll", "vulkan-1.dll", "SDL3.dll" } else [_][]const u8{game_exe};
    for (files) |f| d.deleteFile(io, f) catch |e| switch (e) {
        error.FileNotFound => {},
        else => {
            remove_err = "Could not remove the game. Close it if it is open, then try again.";
            return;
        },
    };
    for ([_][]const u8{ "game", "build" }) |t| d.deleteTree(io, t) catch {
        remove_err = "Could not remove every file. Uninstall again to finish.";
        return;
    };
}

fn openOut(comptime name: []const u8) void {
    var p: [1100:0]u8 = undefined;
    win_open(std.fmt.bufPrintSentinel(&p, os("{s}\\") ++ name, .{std.mem.sliceTo(&out_buf, 0)}, 0) catch return);
}

/// Free space on the install folder's drive, in GB.
fn freeGb() ?u64 {
    const out = std.mem.sliceTo(&out_buf, 0);
    if (!windows) {
        // The nearest folder that exists: the install folder may not yet.
        var p: [1024:0]u8 = undefined;
        var dir: ?[]const u8 = out;
        while (dir) |d| : (dir = std.fs.path.dirname(d)) {
            var st: [14]u64 = undefined; // struct statvfs: f_bsize, f_frsize, f_blocks, f_bfree, f_bavail, ...
            if (statvfs(std.fmt.bufPrintSentinel(&p, "{s}", .{d}, 0) catch return null, &st) == 0) return st[4] * st[1] >> 30;
        }
        return null;
    }
    if (out.len < 3 or out[1] != ':') return null;
    const root: [3:0]u8 = .{ out[0], ':', '\\' };
    var avail: u64 = 0;
    if (GetDiskFreeSpaceExA(&root, &avail, null, null) == 0) return null;
    return avail >> 30;
}
extern "c" fn statvfs(path: [*:0]const u8, buf: *[14]u64) c_int;

// ── GitHub releases (a thread at startup) and the update download ──────────
const Release = struct {
    tag_name: []const u8,
    body: ?[]const u8 = null,
    published_at: ?[]const u8 = null,
    draft: bool = false,
    prerelease: bool = false,
    assets: []const struct { name: []const u8, browser_download_url: []const u8 } = &.{},
};
var news: struct {
    state: std.atomic.Value(enum(u8) { fetching, ok, failed }) = .init(.fetching),
    releases: []const Release = &.{},
    /// The newest release past this version that carries the launcher.
    latest: ?Release = null,
    err: [64]u8 = @splat(0),
    thread: ?std.Thread = null,
    update: std.atomic.Value(enum(u8) { none, downloading, ready, failed }) = .init(.none),
    update_thread: ?std.Thread = null,
    /// What "update" downloads: the newest, or a version picked beside Play.
    target: ?Release = null,
} = .{};

fn fetchNews(io: Io, gpa: std.mem.Allocator) void {
    var arena: std.heap.ArenaAllocator = .init(gpa); // kept: news.releases point into it
    const a = arena.allocator();
    const url = std.mem.span(std.c.getenv("OTOGI_RELEASES_URL") orelse releases_url);
    var body: std.Io.Writer.Allocating = .init(a);
    const ok = if (httpGet(io, a, url, &body.writer)) |status| status == .ok else |_| false;
    if (!ok) {
        _ = std.fmt.bufPrint(&news.err, "no answer from api.github.com", .{}) catch {};
        return news.state.store(.failed, .release);
    }
    news.releases = std.json.parseFromSliceLeaky([]const Release, a, body.written(), .{ .ignore_unknown_fields = true }) catch {
        _ = std.fmt.bufPrint(&news.err, "unexpected reply", .{}) catch {};
        return news.state.store(.failed, .release);
    };
    for (news.releases) |r| {
        if (r.draft or r.prerelease or !logic.newer(r.tag_name, build_info.version)) continue;
        if (news.latest) |l| if (!logic.newer(r.tag_name, l.tag_name)) continue;
        if (hasLauncher(r)) news.latest = r;
    }
    news.state.store(.ok, .release);
}

/// The new launcher to <exe>.new, then swapped in: the running exe can be
/// renamed (to .old, deleted at the next start), not overwritten.
var update_err: [160:0]u8 = @splat(0);
fn updateError() []const u8 {
    return if (update_err[0] != 0) std.mem.sliceTo(&update_err, 0) else "The download is not a launcher exe. Try again later.";
}

/// Why this copy does not update itself (someone else replaces it, or it is read-only), if so.
var no_update: ?[]const u8 = null;

/// Started by a recomp launcher. Quiver leaves RECOMPLAUNCHER (and --play) out when it opens this window before the
/// game, its default, but both launchers always give the data folder.
fn hosted() bool {
    return std.c.getenv("RECOMPLAUNCHER") != null or std.c.getenv("RECOMPLAUNCHER_DATA") != null;
}

fn hasLauncher(r: Release) bool {
    if (no_update != null) return false; // so no update, and no other versions to switch to
    for (r.assets) |x| if (std.mem.eql(u8, x.name, asset_name)) return true;
    return false;
}

/// A listed release by its tag, "v" or not; only once the list is in.
fn release(tag: []const u8) ?Release {
    if (news.state.load(.acquire) != .ok) return null;
    for (news.releases) |r| if (std.mem.eql(u8, std.mem.trimStart(u8, r.tag_name, "v"), std.mem.trimStart(u8, tag, "v"))) return r;
    return null;
}

fn downloadUpdate(io: Io, gpa: std.mem.Allocator) void {
    const ok = swapIn(io, gpa) catch |e| blk: {
        _ = std.fmt.bufPrintSentinel(&update_err, "Update failed ({t}). Check your connection and try again.", .{e}, 0) catch {};
        break :blk false;
    };
    news.update.store(if (ok) .ready else .failed, .release);
}

fn swapIn(io: Io, gpa: std.mem.Allocator) !bool {
    const l = news.target orelse return false;
    const url = for (l.assets) |x| (if (std.mem.eql(u8, x.name, asset_name)) break x.browser_download_url) else return false;
    var p: [1100]u8 = undefined;
    const exe = p[0..try std.process.executablePath(io, &p)];
    const new = try std.fmt.allocPrint(gpa, "{s}.new", .{exe});
    defer gpa.free(new);
    const old = try std.fmt.allocPrint(gpa, "{s}.old", .{exe});
    defer gpa.free(old);
    {
        const f = try Io.Dir.cwd().createFile(io, new, .{});
        defer f.close(io);
        var buf: [64 * 1024]u8 = undefined;
        var w = f.writer(io, &buf);
        if (try httpGet(io, gpa, url, &w.interface) != .ok) return false;
        try w.interface.flush();
    }
    defer Io.Dir.cwd().deleteFile(io, new) catch {}; // gone once swapped in
    {
        const f = try Io.Dir.cwd().openFile(io, new, .{});
        defer f.close(io);
        const magic = if (windows) "MZ" else "\x7fELF";
        var head: [magic.len]u8 = undefined;
        if (try f.readPositionalAll(io, &head, 0) != magic.len or !std.mem.eql(u8, &head, magic)) return false; // not an exe
        if (!windows) try f.setPermissions(io, .executable_file);
    }
    Io.Dir.cwd().deleteFile(io, old) catch {};
    try move(gpa, exe, old);
    move(gpa, new, exe) catch |e| {
        move(gpa, old, exe) catch {};
        return e;
    };
    return true;
}

extern "kernel32" fn MoveFileExW(from: [*:0]const u16, to: [*:0]const u16, flags: u32) callconv(.winapi) i32;

/// A rename that works on the running exe: Zig's Dir.rename opens the file in a
/// way Windows refuses for a loaded image (FileBusy); MoveFileEx does not.
fn move(gpa: std.mem.Allocator, from: []const u8, to: []const u8) !void {
    if (!windows) {
        const a = try gpa.dupeSentinel(u8, from, 0);
        defer gpa.free(a);
        const b = try gpa.dupeSentinel(u8, to, 0);
        defer gpa.free(b);
        if (std.c.rename(a, b) != 0) return error.RenameFailed;
        return;
    }
    const a =try std.unicode.utf8ToUtf16LeAllocZ(gpa, from);
    defer gpa.free(a);
    const b = try std.unicode.utf8ToUtf16LeAllocZ(gpa, to);
    defer gpa.free(b);
    if (MoveFileExW(a, b, 1) == 0) return error.RenameFailed; // MOVEFILE_REPLACE_EXISTING
}

fn deleteOldSelf(io: Io) void {
    var p: [1100]u8 = undefined;
    const n = std.process.executablePath(io, &p) catch return;
    var q: [1110]u8 = undefined;
    Io.Dir.cwd().deleteFile(io, std.fmt.bufPrint(&q, "{s}.old", .{p[0..n]}) catch return) catch {};
}

fn httpGet(io: Io, gpa: std.mem.Allocator, url: []const u8, w: *std.Io.Writer) !std.http.Status {
    var client: std.http.Client = .{ .allocator = gpa, .io = io };
    defer client.deinit();
    const res = try client.fetch(.{ .location = .{ .url = url }, .response_writer = w });
    return res.status;
}

/// A folder of the disc's files (an HDD rip): picked as the folder or as its
/// default.xbe. Null for a disc image.
fn discFolder(io: Io, path: []const u8) ?[]const u8 {
    if (std.ascii.endsWithIgnoreCase(path, ".xbe")) return std.fs.path.dirname(path);
    var d = Io.Dir.cwd().openDir(io, path, .{}) catch return null;
    d.close(io);
    return path;
}

/// default.xbe from a disc image (redump or XISO) or a folder of the disc's files.
fn readXbe(io: Io, gpa: std.mem.Allocator, path: []const u8) ![]u8 {
    if (discFolder(io, path)) |dir| {
        const p = try std.fmt.allocPrint(gpa, os("{s}\\default.xbe"), .{dir});
        defer gpa.free(p);
        return Io.Dir.cwd().readFileAlloc(io, p, gpa, .limited(64 << 20));
    }
    const iso = try Io.Dir.cwd().openFile(io, path, .{});
    defer iso.close(io);
    const img = try xiso.Image.open(io, iso);
    var arena: std.heap.ArenaAllocator = .init(gpa);
    defer arena.deinit();
    for (try img.readDir(arena.allocator(), img.root_sector, img.root_size)) |e| {
        if (!std.ascii.eqlIgnoreCase(e.name, "default.xbe")) continue;
        const data = try gpa.alloc(u8, e.size);
        errdefer gpa.free(data);
        if (try img.file.readPositionalAll(io, data, img.base + @as(u64, e.sector) * 2048) != e.size) return error.Truncated;
        return data;
    }
    return error.NoXbe;
}

// ── Worker ─────────────────────────────────────────────────────────────────

const Ctx = struct {
    io: Io,
    gpa: std.mem.Allocator,
    out: []const u8, // output folder, absolute
    work: []const u8, // <out>\build
    log: Io.File,
    redo: bool = false, // a step ran, so every later step runs too

    fn say(c: *Ctx, comptime f: []const u8, args: anytype) void {
        var buf: [2048]u8 = undefined;
        c.log.writeStreamingAll(c.io, std.fmt.bufPrint(&buf, f ++ "\n", args) catch return) catch {};
    }

    fn path(c: *Ctx, comptime f: []const u8, args: anytype) []const u8 {
        return std.fmt.allocPrint(c.gpa, os(f), args) catch @panic("OOM");
    }

    fn done(c: *Ctx, name: []const u8) bool {
        if (c.redo) return false;
        Io.Dir.cwd().access(c.io, c.path("{s}\\.stamps\\{s}", .{ c.work, name }), .{}) catch return false;
        c.say("[{s}] already done", .{name});
        step_left[step_at.load(.acquire)] = 0;
        return true;
    }

    fn stamp(c: *Ctx, name: []const u8) void {
        Io.Dir.cwd().writeFile(c.io, .{ .sub_path = c.path("{s}\\.stamps\\{s}", .{ c.work, name }), .data = "" }) catch {};
        c.redo = true;
    }

    fn drain(c: *Ctx, f: Io.File) void {
        var buf: [16 * 1024]u8 = undefined;
        while (true) {
            const n = f.readStreaming(c.io, &.{&buf}) catch break;
            if (n == 0) break;
            c.log.writeStreamingAll(c.io, buf[0..n]) catch {};
        }
    }

    /// Run a tool with its output in the log; error unless it exits 0.
    fn run(c: *Ctx, cwd: []const u8, argv: []const []const u8) !void {
        c.say("> {s} (in {s})", .{ std.mem.join(c.gpa, " ", argv) catch "", cwd });
        // Both streams copied to the log here. Given the log file itself (.file),
        // Zig reopens it by name: the tool then writes from offset 0 over the log.
        if (cancel.load(.acquire)) return error.Cancelled;
        var child = try std.process.spawn(c.io, .{ .argv = argv, .cwd = .{ .path = cwd }, .stdin = .ignore, .stdout = .pipe, .stderr = .pipe, .environ_map = env_map, .create_no_window = true, .pgid = if (windows) null else 0 });
        if (windows) {
            if (job) |j| _ = AssignProcessToJobObject(j, child.id.?);
        }
        if (!windows) tool_pgid.store(child.id.?, .release); // its own group: Stop kills it and what it started
        defer tool_pgid.store(0, .release);
        const err_thread = try std.Thread.spawn(.{}, Ctx.drain, .{ c, child.stderr.? });
        c.drain(child.stdout.?);
        err_thread.join();
        const term = try child.wait(c.io);
        if (cancel.load(.acquire)) return error.Cancelled;
        if (!term.success()) {
            c.say("{s} failed: {f}", .{ std.fs.path.basename(argv[0]), term });
            return error.ToolFailed;
        }
    }
};

/// Before a worker thread starts.
fn armBuild() void {
    cancel.store(false, .release);
    step_left = step_secs;
    step_left[6] *= slowFactor("build");
    result = .none;
    started_ms = GetTickCount64();
    running.store(true, .release);
}

// ── Without a window, for recomp launchers (recomplauncher.json) ───────────

/// A line on stdout, where the recomp launcher reads it.
fn tell(io: Io, comptime f: []const u8, args: anytype) void {
    var buf: [2048]u8 = undefined;
    Io.File.stdout().writeStreamingAll(io, std.fmt.bufPrint(&buf, f ++ "\n", args) catch return) catch {};
}

/// Linux has no job object, and Quiver cancels by killing (SIGKILL) only the process it started, which cannot react.
/// So that process only waits for a second one that does the work: the kernel tells it when the first is gone.
fn supervise(io: Io, args: []const [:0]const u8) u8 {
    var argv: [8][]const u8 = undefined;
    if (args.len > argv.len) return 2;
    for (args, argv[0..args.len]) |a, *o| o.* = a;
    argv[0] = "/proc/self/exe";
    argv[1] = logic.prepare_supervised;
    var child = std.process.spawn(io, .{ .argv = argv[0..args.len] }) catch |e| {
        tell(io, "Could not start the setup: {t}", .{e});
        return 1;
    };
    return switch (child.wait(io) catch return 1) {
        .exited => |code| @truncate(code),
        else => 1,
    };
}

/// In the second process: stop the running tool, and what it started, when told to stop or when the first one is gone.
fn stopWithParent() void {
    const act: std.posix.Sigaction = .{ .handler = .{ .handler = onStop }, .mask = std.posix.sigemptyset(), .flags = 0 };
    for ([_]std.posix.SIG{ .TERM, .INT, .HUP }) |s| std.posix.sigaction(s, &act, null);
    _ = std.os.linux.prctl(@intFromEnum(std.os.linux.PR.SET_PDEATHSIG), @intFromEnum(std.posix.SIG.TERM), 0, 0, 0);
}

fn onStop(_: std.posix.SIG) callconv(.c) void {
    const pg = tool_pgid.load(.acquire);
    if (pg > 0) _ = std.c.kill(-pg, .KILL);
    std.c._exit(143);
}

/// --prepare: build the game into out from the disc image or folder game ("" = from the files an
/// earlier run extracted). "progress <0..1> <text>" lines while it works; the exit code.
/// Runs again after every update, so a finished build of this version returns at once.
/// Two stamps of its own: "version" (whose build the others are), "prepared" (all done).
fn prepare(io: Io, gpa: std.mem.Allocator, game: []const u8, out: []const u8) u8 {
    const cwd = Io.Dir.cwd();
    if (!windows) stopWithParent();
    tell(io, "progress 0.01 Checking your copy", .{});
    _ = std.fmt.bufPrintSentinel(&out_buf, "{s}", .{out}, 0) catch return 1;
    _ = std.fmt.bufPrintSentinel(&iso_buf, "{s}", .{game}, 0) catch return 1;
    var b: [1200]u8 = undefined;
    const stamps = std.fmt.bufPrint(&b, os("{s}\\build\\.stamps"), .{out}) catch return 1;
    cwd.createDirPath(io, stamps) catch |e| {
        tell(io, "Cannot write to {s}: {t}", .{ out, e });
        return 1;
    };
    var dir = cwd.openDir(io, stamps, .{}) catch return 1;
    defer dir.close(io);
    var old: [128]u8 = undefined;
    if (!std.mem.eql(u8, dir.readFile(io, "version", &old) catch "", version)) {
        dir.deleteFile(io, "prepared") catch {};
        for (stamp_names) |s| if (s.len != 0 and !std.mem.eql(u8, s, "extract")) dir.deleteFile(io, s) catch {};
        dir.writeFile(io, .{ .sub_path = "version", .data = version }) catch |e| {
            tell(io, "Cannot write to {s}: {t}", .{ out, e });
            return 1;
        };
    } else if (hasStamp(io, "prepared") and hasFile(io, game_exe)) {
        tell(io, "progress 1 Already built", .{});
        return 0;
    }
    dir.deleteFile(io, "prepared") catch {};
    if (!hasStamp(io, "extract")) {
        const why: ?[]const u8 = if (readXbe(io, gpa, game)) |data|
            (if (logic.checkXbe(data) == .wrong_game) "This is not Otogi: Myth of Demons (USA). Other games and the Japanese release are not supported." else null)
        else |_|
            "Cannot read an Xbox game from this. Choose your disc image, or the folder with default.xbe.";
        if (why) |y| {
            tell(io, "wrong-input game {s}", .{y});
            return 1;
        }
    }

    makeJob();
    armBuild();
    const total = @max(estimateFromStamps(io), 1);
    const t = std.Thread.spawn(.{}, worker, .{ io, gpa }) catch return 1;
    var shown: f32 = 0;
    while (running.load(.acquire)) {
        const f = std.math.clamp(1 - secsLeft() / total, @max(shown, 0.02), 0.99);
        if (f - shown >= 0.005) {
            shown = f;
            tell(io, "progress {d:.3} {s}", .{ f, steps[@min(step_at.load(.acquire), steps.len - 1)] });
        }
        io.sleep(.fromMilliseconds(500), .awake) catch {};
    }
    t.join();
    // All the build said, for the launcher's full log; it shows the last lines, so the reason goes last.
    if (cwd.readFileAlloc(io, std.fmt.bufPrint(&b, os("{s}\\setup.log"), .{out}) catch return 1, gpa, .limited(64 << 20))) |log| {
        Io.File.stdout().writeStreamingAll(io, log) catch {};
    } else |_| {}
    if (result != .ok) {
        tell(io, "{s}", .{std.mem.sliceTo(&fail_msg, 0)});
        return 1;
    }
    dir.writeFile(io, .{ .sub_path = "prepared", .data = "" }) catch return 1;
    tell(io, "progress 1 Ready to play", .{});
    return 0;
}

/// --play: the game from out, for as long as it runs; its exit code.
fn playNow(io: Io, out: []const u8) u8 {
    std.process.setCurrentPath(io, out) catch {
        tell(io, "The game is not built yet: run its setup first ({s})", .{out});
        return 1;
    };
    const argv: []const []const u8 = &.{if (windows) game_exe else "./" ++ game_exe};
    if (!windows) {
        const e = std.process.replace(io, .{ .argv = argv });
        tell(io, "Could not start the game: {t}", .{e});
        return 1;
    }
    makeJob(); // stopping this process stops the game
    var child = std.process.spawn(io, .{ .argv = argv, .stdin = .ignore, .stdout = .ignore, .stderr = .ignore }) catch |e| {
        tell(io, "Could not start the game: {t}", .{e});
        return 1;
    };
    if (job) |j| _ = AssignProcessToJobObject(j, child.id.?);
    const term = child.wait(io) catch return 1;
    return switch (term) {
        .exited => |code| @truncate(code),
        else => 1,
    };
}

fn worker(io: Io, gpa: std.mem.Allocator) void {
    defer running.store(false, .release);
    step_at.store(0, .release);
    const out = std.mem.sliceTo(&out_buf, 0);
    Io.Dir.cwd().createDirPath(io, out) catch {};
    const log = Io.Dir.cwd().createFile(io, std.fmt.allocPrint(gpa, os("{s}\\setup.log"), .{out}) catch return, .{}) catch |e| return fail("cannot write to the output folder: {t}", .{e});
    defer log.close(io);
    var c: Ctx = .{ .io = io, .gpa = gpa, .out = out, .work = std.fmt.allocPrint(gpa, os("{s}\\build"), .{out}) catch return, .log = log };
    Io.Dir.cwd().createDirPath(io, c.path("{s}\\.stamps", .{c.work})) catch {};
    defer finished_ms = GetTickCount64();
    systemInfo(&c);
    pipeline(&c) catch |e| {
        if (e == error.Cancelled) {
            c.say("Stopped by the user.", .{});
            return fail("{s}", .{"Stopped. Build again to pick up from the last finished step."});
        }
        c.say("FAILED: {t}", .{e});
        const at = step_at.load(.acquire);
        if (result == .failed) return;
        if (at == 3 or at == 4) fail("Could not download the build tools ({t}). Check your internet connection and try again.", .{e}) else fail("{s}: {t}", .{ steps[at], e });
        return;
    };
    c.say(os("Done: {s}\\") ++ game_exe, .{out});
    result = .ok;
}

/// Kill whatever tool runs now (and its children); the worker stops at the
/// next step boundary. In-process steps (extract, downloads) finish first.
fn stopBuild() void {
    cancel.store(true, .release);
    if (windows) {
        if (job) |j| _ = TerminateJobObject(j, 1);
    }
    if (!windows) {
        const pg = tool_pgid.load(.acquire);
        if (pg > 0) _ = std.c.kill(-pg, .KILL);
    }
}

fn fail(comptime f: []const u8, args: anytype) void {
    _ = std.fmt.bufPrintSentinel(&fail_msg, f, args, 0) catch {};
    result = .failed;
}

fn next(c: *Ctx, i: u32) !void {
    if (cancel.load(.acquire)) return error.Cancelled;
    step_ms = GetTickCount64();
    step_at.store(i, .release);
    c.say("== {s} (at {d:.1} s)", .{ steps[i], @as(f64, @floatFromInt(GetTickCount64() - started_ms)) / 1000 });
}

/// The top of every setup.log: what a bug report needs to know.
fn systemInfo(c: *Ctx) void {
    const iso = std.mem.sliceTo(&iso_buf, 0);
    const iso_size = if (Io.Dir.cwd().statFile(c.io, iso, .{})) |st| st.size else |_| 0;
    var m: [400]u8 = undefined;
    c.say("Otogi XUnchain launcher {s}", .{version});
    c.say("{s}", .{machine(&m)});
    if (iso.len == 0) c.say("disc image: none picked", .{}) else c.say("disc image {s} ({d} bytes)", .{ iso, iso_size });
    c.say("install folder {s} ({?d} GB free)", .{ c.out, freeGb() });
}

/// "Windows 10.0 build 26200; CPU ...; 31 GB RAM; GPU ...": for setup.log and bug reports.
fn machine(buf: []u8) []const u8 {
    if (!windows) {
        var k: [256]u8 = undefined;
        var d: [4096]u8 = undefined;
        var cpu: [4096]u8 = undefined;
        return std.fmt.bufPrint(buf, "Linux {s} ({s}); CPU {s}; {d} GB RAM; GPU {s}", .{ sysField("/proc/sys/kernel/osrelease", "", &k), sysField("/etc/os-release", "PRETTY_NAME=", &d), sysField("/proc/cpuinfo", "model name", &cpu), ram_gb, std.mem.span(win_gpu_name()) }) catch "";
    }
    var v: OsVersion = .{};
    _ = RtlGetVersion(&v);
    var cpu: [128]u8 = @splat(0);
    var cpu_len: u32 = cpu.len;
    _ = RegGetValueA(0x80000002, "HARDWARE\\DESCRIPTION\\System\\CentralProcessor\\0", "ProcessorNameString", 0x2, null, &cpu, &cpu_len); // HKLM, RRF_RT_REG_SZ
    return std.fmt.bufPrint(buf, "Windows {d}.{d} build {d}; CPU {s}; {d} GB RAM; GPU {s}", .{ v.major, v.minor, v.build, std.mem.trim(u8, std.mem.sliceTo(&cpu, 0), " "), ram_gb, std.mem.span(win_gpu_name()) }) catch "";
}

/// The rest of the first line starting with `key` in a small system file, or "".
fn sysField(path: [*:0]const u8, key: []const u8, buf: []u8) []const u8 {
    const fd = std.c.open(path, .{});
    if (fd < 0) return "";
    defer _ = std.c.close(fd);
    const n = std.c.read(fd, buf.ptr, buf.len);
    var lines = std.mem.splitScalar(u8, buf[0..@intCast(@max(n, 0))], '\n');
    while (lines.next()) |l| if (std.mem.startsWith(u8, l, key)) return std.mem.trim(u8, l[key.len..], " \t:=\"");
    return "";
}

const OsVersion = extern struct { size: u32 = @sizeOf(OsVersion), major: u32 = 0, minor: u32 = 0, build: u32 = 0, platform: u32 = 0, csd: [128]u16 = @splat(0) };
extern "ntdll" fn RtlGetVersion(v: *OsVersion) callconv(.winapi) i32;
extern "advapi32" fn RegGetValueA(key: usize, sub: [*:0]const u8, value: [*:0]const u8, flags: u32, kind: ?*u32, data: *anyopaque, len: *u32) callconv(.winapi) i32;

fn pipeline(c: *Ctx) !void {
    const io = c.io;
    const cwd = Io.Dir.cwd();

    // Once game\ is extracted the disc is not needed again (an update rebuilds
    // without it).
    try next(c, 0);
    // Linux: the game links the system's SDL3, EGL and GL ES (build.zig brings
    // their headers); without them the link fails, so say it now, not after the lift.
    if (!windows) for ([_][]const u8{ "libSDL3.so", "libEGL.so", "libGLESv2.so" }) |l| {
        for ([_][]const u8{ "/usr/lib/x86_64-linux-gnu", "/usr/lib64", "/usr/lib" }) |d| {
            if (cwd.access(io, c.path("{s}/{s}", .{ d, l }), .{})) |_| break else |_| {}
        } else {
            fail("{s} is missing: install SDL3, EGL and GL ES first (Ubuntu: sudo apt install libsdl3-dev libegl-dev libgles-dev), see the README.", .{l});
            return error.MissingLibraries;
        }
    };
    const iso_path = std.mem.sliceTo(&iso_buf, 0);
    const extracted = if (cwd.access(io, c.path("{s}\\.stamps\\extract", .{c.work}), .{})) |_| true else |_| false;
    var restored: ?[]u8 = null; // default.xbe with the media patch undone
    if (extracted) {
        c.say("game files already extracted; the disc is not needed", .{});
    } else {
        const data = readXbe(io, c.gpa, iso_path) catch |e| {
            fail("{s}", .{"Cannot read an Xbox game from the disc image."});
            return e;
        };
        c.say("default.xbe SHA-1 {s}", .{&logic.sha1Hex(data)});
        switch (logic.checkXbe(data)) {
            .match => {},
            .media_patched => {
                c.say(os("default.xbe has extract-xiso's media patch; game\\default.xbe gets the original byte back"), .{});
                restored = data;
            },
            .other_dump => c.say("WARNING: default.xbe is Otogi (USA) but not the known dump (SHA-1 {s}); building anyway", .{logic.xbe_sha1}),
            .wrong_game => {
                fail("{s}", .{"This is not Otogi: Myth of Demons (USA). Other games and the Japanese release are not supported."});
                return error.WrongDisc;
            },
        }
    }

    try next(c, 1);
    if (!c.done("extract")) {
        const game_path = c.path("{s}\\game", .{c.out});
        if (discFolder(io, iso_path)) |dir| {
            // ponytail: same-folder check by spelling only; picking the install's own game\ is the case it guards.
            if (!std.ascii.eqlIgnoreCase(dir, game_path)) try copyTree(io, c.gpa, dir, game_path);
            c.say("copied the game files from {s}", .{dir});
        } else {
            const iso = try cwd.openFile(io, iso_path, .{});
            defer iso.close(io);
            const img = try xiso.Image.open(io, iso);
            var game = try cwd.createDirPathOpen(io, game_path, .{});
            defer game.close(io);
            c.say("extracted {d} files", .{try img.unpack(c.gpa, game, img.root_sector, img.root_size)});
        }
        if (restored) |d| try cwd.writeFile(io, .{ .sub_path = c.path("{s}\\default.xbe", .{game_path}), .data = d });
        c.stamp("extract");
    }

    try next(c, 2);
    if (!c.done("source")) {
        try unzipBytes(c, source_zip, c.work);
        c.stamp("source");
    }
    // The source has no .git: build.zig takes the commit from here instead.
    try cwd.writeFile(c.io, .{ .sub_path = c.path("{s}\\commit.txt", .{c.work}), .data = commit });

    // Zig's cache (packages too) stays in the build folder; zig build has
    // no flag for it, the child inherits this.
    try env_map.put("ZIG_GLOBAL_CACHE_DIR", c.path("{s}\\zig-cache", .{c.work}));

    try next(c, 3);
    const tools = c.path("{s}\\tools", .{c.work});
    const zig = c.path("{s}\\" ++ zig_dir ++ (if (windows) "\\zig.exe" else "\\zig"), .{tools});
    if (!c.done("zig")) {
        if (windows) try unzipFile(c, try fetch(c, zig_dl), tools) else try untar(c, try fetch(c, zig_dl), tools, zig_dir);
        // build.zig.zon's packages (ANGLE, SDL3, RmlUi, FreeType) now, not minutes later
        // in the compile: a network failure should cost seconds.
        var attempt: u32 = 1;
        while (true) : (attempt += 1) {
            if (c.run(c.work, &.{ zig, "build", "--fetch" })) break else |e| {
                if (e == error.Cancelled or attempt == tries) return e;
                c.say("retrying ({d} of {d})", .{ attempt + 1, tries });
            }
        }
        c.stamp("zig");
    }

    try next(c, 4);
    const py_dir = c.path("{s}\\tools\\python", .{c.work});
    const python = c.path(if (windows) "{s}\\python.exe" else "{s}\\bin\\python3", .{py_dir});
    if (!c.done("python")) {
        if (windows) {
            try unzipFile(c, try fetch(c, python_dl), py_dir);
            try unzipFile(c, try fetch(c, capstone_dl), c.path("{s}\\Lib\\site-packages", .{py_dir}));
            // Embeddable Python reads its whole sys.path from this file.
            try cwd.writeFile(io, .{ .sub_path = c.path("{s}\\python314._pth", .{py_dir}), .data = c.path("python314.zip\n.\nLib\\site-packages\n{s}\\xboxrecomp\n", .{c.work}) });
        } else {
            // A whole Python (its folder is "python"); -m finds the toolkit from the working folder.
            try untar(c, try fetch(c, python_dl), tools, "python");
            try unzipFile(c, try fetch(c, capstone_dl), c.path("{s}\\lib\\python3.14\\site-packages", .{py_dir}));
        }
        c.stamp("python");
    }

    try next(c, 5);
    if (!c.done("lift")) {
        const tk = c.path("{s}\\xboxrecomp", .{c.work});
        const xbe = c.path("{s}\\game\\default.xbe", .{c.out});
        try c.run(tk, &.{ python, "-u", "-m", "tools.xbe_parser", xbe, "--json", c.path("{s}\\game\\otogi_analysis.json", .{c.out}) });
        try c.run(tk, &.{ python, "-u", "-m", "tools.disasm", xbe });
        try c.run(tk, &.{ python, "-u", "-m", "tools.func_id", xbe });
        try c.run(tk, &.{ python, "-u", "-m", "tools.abi_analysis", xbe });
        try c.run(tk, &.{ python, "-u", "-m", "tools.recomp", xbe, "--all", "--split", "250", "--gen-dir", "../src/recomp/gen", "--exclude-manual", "../seeds/manual.h" });
        c.stamp("lift");
    }

    try next(c, 6);
    if (!c.done("build")) {
        // Sneak King's lift needed ~16 GB to compile in parallel.
        const jobs: []const u8 = if (ram_gb != 0 and ram_gb < 16) "-j1" else "-j4";
        try c.run(c.work, &.{ zig, "build", jobs, "--prefix", c.out, "--prefix-exe-dir", "." });
        c.stamp("build");
    }

    try next(c, 7);
    try writeSettings(c);
    installSelf(c);
}

/// The launcher into the install folder, so it travels with the game and the
/// next update lands there.
fn installSelf(c: *Ctx) void {
    if (hosted()) return; // it updates its own copy; one here would go stale
    var p: [1100]u8 = undefined;
    const self = p[0 .. std.process.executablePath(c.io, &p) catch return];
    const dest = c.path("{s}\\" ++ asset_name, .{c.out});
    if (std.ascii.eqlIgnoreCase(self, dest)) return;
    Io.Dir.copyFileAbsolute(self, dest, c.io, .{}) catch |e| return c.say("could not copy the launcher to {s}: {t}", .{ dest, e });
    c.say("launcher copied to {s}", .{dest});
}

/// <out>\settings.ini, beside otogi.exe: a header with the version and this
/// version's changelog notes, then the template (the repo's settings.ini, one
/// comment per setting). Values the player already set are kept, and settings
/// the template does not know are carried over at the end.
fn writeSettings(c: *Ctx) !void {
    const io = c.io;
    const cwd = Io.Dir.cwd();
    const dest = c.path("{s}\\settings.ini", .{c.out});
    const tmpl = try cwd.readFileAlloc(io, c.path("{s}\\settings.ini", .{c.work}), c.gpa, .limited(64 * 1024));
    const old_text = cwd.readFileAlloc(io, dest, c.gpa, .limited(64 * 1024)) catch "";
    var old: std.StringArrayHashMapUnmanaged([]const u8) = .empty;
    var lines = std.mem.tokenizeAny(u8, old_text, "\r\n");
    while (lines.next()) |line| if (logic.setting(line)) |kv| if (kv[1].len != 0) try old.put(c.gpa, kv[0], kv[1]);

    var out: std.Io.Writer.Allocating = .init(c.gpa);
    const w = &out.writer;
    var today: [16]u8 = undefined;
    try w.print("; Otogi XUnchain {s}: Otogi: Myth of Demons, PC recompilation\n", .{version});
    try w.print("; Written by otogi-xunchain on {s}. Rebuilding keeps your values.\n", .{date(&today,@intCast(Io.Clock.real.now(io).nanoseconds))});
    // This version's section of CHANGELOG.md (in the unpacked source).
    const log = cwd.readFileAlloc(io, c.path("{s}\\CHANGELOG.md", .{c.work}), c.gpa, .limited(1 << 20)) catch "";
    const head = "## [" ++ build_info.version ++ "]";
    if (std.mem.indexOf(u8, log, head)) |at| {
        const body = log[at..];
        const end = std.mem.indexOfPos(u8, body, head.len, "\n## [") orelse body.len;
        // "## [0.6.0] - 2026-11-01" -> "What's in v0.6.0 (2026-11-01):"
        const heading = std.mem.trimEnd(u8, body[0 .. std.mem.indexOfScalar(u8, body, '\n') orelse body.len], "\r ");
        const date_ = if (std.mem.indexOf(u8, heading, "] - ")) |d| heading[d + 4 ..] else "";
        try w.print(";\n; What's in v{s}{s}{s}{s}:\n", .{ build_info.version, if (date_.len != 0) " (" else "", date_, if (date_.len != 0) ")" else "" });
        var it = std.mem.splitScalar(u8, body[0..end], '\n');
        _ = it.next(); // the heading
        while (it.next()) |raw| {
            const l = std.mem.trimEnd(u8, raw, "\r ");
            if (l.len != 0) try w.print(";   {s}\n", .{l});
        }
    }
    try w.writeAll(";\n");

    var known_keys: std.StringHashMapUnmanaged(void) = .empty;
    var tl = std.mem.splitScalar(u8, std.mem.trimEnd(u8, tmpl, "\r\n"), '\n');
    while (tl.next()) |raw| {
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (logic.setting(line)) |kv| {
            try known_keys.put(c.gpa, kv[0], {});
            if (old.get(kv[0])) |v| {
                try w.print("{s} = {s}\n", .{ kv[0], v });
                continue;
            }
        }
        try w.print("{s}\n", .{line});
    }
    var first = true;
    for (old.keys(), old.values()) |k, v| {
        if (known_keys.contains(k)) continue;
        if (first) try w.writeAll("\n; Kept from your earlier settings.ini.\n");
        first = false;
        try w.print("{s} = {s}\n", .{ k, v });
    }
    try cwd.writeFile(io, .{ .sub_path = dest, .data = out.written() });
    c.say("wrote {s} ({d} of your values kept)", .{ dest, old.count() });
}

/// Download into <work>\downloads (kept between runs) and check its SHA-256.
fn fetch(c: *Ctx, d: Download) ![]const u8 {
    const io = c.io;
    const dir = c.path("{s}\\downloads", .{c.work});
    try Io.Dir.cwd().createDirPath(io, dir);
    const dest = c.path("{s}\\{s}", .{ dir, d.name });
    if (sha256File(c, dest)) |h| if (std.mem.eql(u8, &h, d.sha256)) return dest;
    c.say("downloading {s}", .{d.url});
    var attempt: u32 = 1;
    while (true) : (attempt += 1) {
        if (download(c, d.url, dest)) break else |e| {
            if (attempt == tries or cancel.load(.acquire)) return e;
            c.say("download failed: {t}; retrying ({d} of {d})", .{ e, attempt + 1, tries });
        }
    }
    const h = sha256File(c, dest) orelse return error.DownloadFailed;
    if (!std.mem.eql(u8, &h, d.sha256)) {
        c.say("{s}: SHA-256 {s}, expected {s}", .{ d.name, &h, d.sha256 });
        return error.HashMismatch;
    }
    return dest;
}

/// A download that fails is tried this many times in all.
const tries = 3;

fn download(c: *Ctx, url: []const u8, dest: []const u8) !void {
    const f = try Io.Dir.cwd().createFile(c.io, dest, .{});
    defer f.close(c.io);
    var buf: [64 * 1024]u8 = undefined;
    var w = f.writer(c.io, &buf);
    const status = try httpGet(c.io, c.gpa, url, &w.interface);
    try w.interface.flush();
    if (status != .ok) {
        c.say("HTTP {d}", .{@intFromEnum(status)});
        return error.DownloadFailed;
    }
}

fn sha256File(c: *Ctx, p: []const u8) ?[64]u8 {
    const f = Io.Dir.cwd().openFile(c.io, p, .{}) catch return null;
    defer f.close(c.io);
    var h = std.crypto.hash.sha2.Sha256.init(.{});
    var buf: [256 * 1024]u8 = undefined;
    var off: u64 = 0;
    while (true) {
        const n = f.readPositionalAll(c.io, &buf, off) catch return null;
        if (n == 0) break;
        h.update(buf[0..n]);
        off += n;
    }
    return std.fmt.bytesToHex(h.finalResult(), .lower);
}

fn unzipFile(c: *Ctx, zip: []const u8, dest: []const u8) !void {
    c.say("unpacking {s}", .{std.fs.path.basename(zip)});
    var d = try Io.Dir.cwd().createDirPathOpen(c.io, dest, .{});
    defer d.close(c.io);
    const f = try Io.Dir.cwd().openFile(c.io, zip, .{});
    defer f.close(c.io);
    var buf: [64 * 1024]u8 = undefined;
    var r = f.reader(c.io, &buf);
    // std.zip will not overwrite, and a step stopped part-way leaves files
    // behind: delete the zip's own files first (nothing else in dest).
    {
        var it = try std.zip.Iterator.init(&r);
        var name_buf: [std.fs.max_path_bytes]u8 = undefined;
        while (try it.next()) |e| {
            const name = try e.getFilename(&r, &name_buf, .{ .allow_backslashes = true });
            if (name.len != 0 and name[name.len - 1] != '/') d.deleteFile(c.io, name) catch {};
        }
    }
    try std.zip.extract(d, &r, .{ .allow_backslashes = true });
}

/// A .tar.xz or .tar.gz into `dest`; its top folder `top` is replaced whole
/// (a step stopped part-way leaves one behind).
fn untar(c: *Ctx, archive: []const u8, dest: []const u8, top: []const u8) !void {
    c.say("unpacking {s}", .{std.fs.path.basename(archive)});
    var d = try Io.Dir.cwd().createDirPathOpen(c.io, dest, .{});
    defer d.close(c.io);
    try d.deleteTree(c.io, top);
    const f = try Io.Dir.cwd().openFile(c.io, archive, .{});
    defer f.close(c.io);
    var buf: [64 * 1024]u8 = undefined;
    var r = f.reader(c.io, &buf);
    if (std.mem.endsWith(u8, archive, ".xz")) {
        var x: std.compress.xz.Decompress = try .init(&r.interface, c.gpa, try c.gpa.alloc(u8, 64 * 1024));
        defer x.deinit();
        try std.tar.extract(c.io, d, &x.reader, .{});
    } else {
        var win: [std.compress.flate.max_window_len]u8 = undefined;
        var g: std.compress.flate.Decompress = .init(&r.interface, .gzip, &win);
        try std.tar.extract(c.io, d, &g.reader, .{});
    }
}

fn unzipBytes(c: *Ctx, bytes: []const u8, dest: []const u8) !void {
    const tmp = c.path("{s}\\source.zip", .{c.work});
    try Io.Dir.cwd().writeFile(c.io, .{ .sub_path = tmp, .data = bytes });
    try unzipFile(c, tmp, dest);
}
