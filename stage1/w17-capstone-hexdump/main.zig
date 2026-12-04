const std = @import("std");
const linux = std.os.linux;
const fmt = @import("format.zig");
const io = @import("io.zig");

// Buildin Hexdump from scratch.
// zig build-exe main.zig -O ReleaseFast -femit-bin=hexdump

const CliError = error{
    MissingArgumentValue,
    InvalidNumber,
    UnknownFlag,
    TooManyFiles,
};

const Config = struct {
    path: ?[:0]const u8 = null,
    skip: usize = 0,
    limit: ?usize = null,
    show_help: bool = false,
};

var stop_sig = std.atomic.Value(u8).init(0);

fn onSignal(sig: linux.SIG) callconv(.c) void {
    stop_sig.store(@intCast(@intFromEnum(sig)), .release);
}

fn installSignals() void {
    const act = linux.Sigaction{
        .handler = .{ .handler = onSignal },
        .mask = linux.sigemptyset(),
        .flags = 0,
    };
    _ = linux.sigaction(.INT, &act, null);
    _ = linux.sigaction(.TERM, &act, null);

    const ign = linux.Sigaction{
        .handler = .{ .handler = linux.SIG.IGN },
        .mask = linux.sigemptyset(),
        .flags = 0,
    };
    _ = linux.sigaction(.PIPE, &ign, null);
}

fn parseArgs(argv: std.process.Args.Vector) CliError!Config {
    var cfg = Config{};
    var i: usize = 1;

    while (i < argv.len) : (i += 1) {
        const arg = std.mem.span(argv[i]);
        if (std.mem.eql(u8, arg, "-h") or std.mem.eql(u8, arg, "--help")) {
            cfg.show_help = true;
        } else if (std.mem.eql(u8, arg, "-s")) {
            if ((i + 1) >= argv.len) return error.MissingArgumentValue;
            i += 1;
            cfg.skip =std.fmt.parseInt(usize, std.mem.span(argv[i]), 0) catch return error.InvalidNumber;
        } else if (std.mem.eql(u8, arg, "-n")) {
            if ((i + 1) >= argv.len) return error.MissingArgumentValue;
            i += 1;
            cfg.limit =std.fmt.parseInt(usize, std.mem.span(argv[i]), 0) catch return error.InvalidNumber;
        } else if (arg.len > 0 and arg[0] == '-') {
            return error.UnknownFlag;
        } else {
            if (cfg.path != null) return error.TooManyFiles;
            cfg.path = arg;
        }
    }

    return cfg;
}

fn dump(cfg: Config) io.IoError!void {
    var fd: i32 = 0;
    var opened = false;
    if (cfg.path) |p| {
        const rc = linux.open(p.ptr, .{ .ACCMODE = .RDONLY }, 0);
        if (linux.errno(rc) != .SUCCESS) return error.OpenFailed;
        fd = @intCast(rc);
        opened = true;
    }
    defer if (opened) {
        _ = linux.close(fd);
    };

    var reader = io.BufReader{ .fd = fd, .stop_sig = &stop_sig };
    var writer = io.BufWriter{ .fd = 1 };
    errdefer writer.flush() catch {};

    var offset: usize = 0;
    while (offset < cfg.skip) : (offset += 1) {
        _ = (try reader.readByte()) orelse return;
    }

    var chunk: [16]u8 = undefined;
    var line_buf: [80]u8 = undefined;
    var total_read: usize = 0;

    while (true) {
        const to_read: usize = if (cfg.limit) |lim|
            @min(16, lim - total_read)
        else
            16;
        if (to_read == 0) break;

        const n = try reader.readFull(chunk[0..to_read]);
        if (n == 0) break;

        const line = fmt.formatLine(offset, chunk[0..n], &line_buf);
        try writer.writeAll(line);

        offset += n;
        total_read += n;
    }

    if (total_read > 0) {
        var off_buf: [9]u8 = undefined;
        try writer.writeAll(fmt.formatOffset(offset, &off_buf));
    }

    try writer.flush();
}

pub fn main(init: std.process.Init.Minimal) u8 {
    installSignals();
    const cfg = parseArgs(init.args.vector) catch |err| {
        std.debug.print("hexdump: invalid arguments ({s})\n", .{@errorName(err)});
        return 1;
    };
    if (cfg.show_help) {
        std.debug.print("Usage: hexdump [-s offset] [-n length] [-h] [FILE]\n", .{});
        return 0;
    }

    dump(cfg) catch |err| switch (err) {
        error.BrokenPipe => return 0,
        error.Interrupted => return 128 + stop_sig.load(.acquire),
        else => {
            std.debug.print("hexdump: I/O error({s})\n", .{@errorName(err)});
            return 1;
        },
    };
    return 0;
}
