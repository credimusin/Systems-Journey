const std = @import("std");
const linux = std.os.linux;

pub const IoError = error{
    OpenFailed,
    ReadFailed,
    WriteFailed,
    BrokenPipe,
    Interrupted,
};

pub const BufReader = struct {
    fd: i32,
    stop_sig: *const std.atomic.Value(u8),
    buf: [4096]u8 = undefined,
    pos: usize = 0,
    end: usize = 0,

    pub fn readByte(self: *BufReader) IoError!?u8 {
        if (self.stop_sig.load(.acquire) != 0) return error.Interrupted;
        
        if (self.pos == self.end) {
            while (true) {
                const rc = linux.read(self.fd, &self.buf, self.buf.len);
                const err = linux.errno(rc);

                if (err == .INTR) {
                    if (self.stop_sig.load(.acquire) != 0) {
                        return error.Interrupted;
                    } else {
                        continue;
                    }
                }
                if (err != .SUCCESS) return error.ReadFailed;
                if (rc == 0) return null;

                self.pos = 0;
                self.end = rc;
                break;
            }
        }

        const b = self.buf[self.pos];
        self.pos += 1;
        return b;
    }

    pub fn readFull(self: *BufReader, dest: []u8) IoError!usize {
        var filled: usize = 0;

        while (filled < dest.len) {
            const b = (try self.readByte()) orelse break;
            dest[filled] = b;
            filled += 1; 
        }

        return filled;
    }
};

pub const BufWriter = struct {
    fd: i32,
    buf: [4096]u8 = undefined,
    len: usize = 0,

    pub fn flush(self: *BufWriter) IoError!void {
        var written:usize = 0;

        while (written < self.len) {
            const ptr = self.buf[written..self.len].ptr;
            const left = self.len - written;
            const rc = linux.write(self.fd, ptr, left);
            const err = linux.errno(rc);

            if (err == .INTR) continue;
            if (err == .PIPE) return error.BrokenPipe;
            if (err != .SUCCESS) return error.WriteFailed;

            written += rc;
        }
        self.len = 0;
    }

    pub fn writeAll(self: *BufWriter, data: []const u8) IoError!void {
        for (data) |b| {
            if (self.len == self.buf.len) {
                try self.flush();
            }

            self.buf[self.len] = b;
            self.len += 1;
        }
    }
};

test "BufWriter and BufReader roundtrip over pipe" {
    var fds: [2]i32 = undefined;
    try std.testing.expectEqual(linux.E.SUCCESS, linux.errno(linux.pipe(&fds)));
    defer _ = linux.close(fds[0]);

    var stop_sig = std.atomic.Value(u8).init(0);

    var writer = BufWriter{ .fd = fds[1] };
    try writer.writeAll("Hello, Zig!\n");
    try writer.flush();
    _ = linux.close(fds[1]);

    var reader =BufReader{ .fd = fds[0], .stop_sig = &stop_sig };
    var out: [16]u8 = undefined;
    const n = try reader.readFull(&out);
    try std.testing.expectEqualStrings("Hello, Zig!\n", out[0..n]);
    try std.testing.expectEqual(@as(usize, 0), try reader.readFull(&out));

    stop_sig.store(2, .release);
    try std.testing.expectError(error.Interrupted, reader.readFull(&out));
}
