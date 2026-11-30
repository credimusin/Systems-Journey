const std = @import("std");
const linux = std.os.linux;

const BufReader = struct {
    fd: i32,
    buf: [4096]u8 = undefined,
    pos: usize = 0,
    end: usize = 0,

    pub fn readByte(self: *BufReader) !?u8 {
        if (self.pos == self.end) {
            while (true) {
                const rc = linux.read(self.fd, &self.buf, self.buf.len);
                const err = linux.errno(rc);

                if (err == .INTR) continue;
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
};

const BufWriter = struct {
    fd: i32,
    buf: [4096]u8 = undefined,
    len: usize = 0,

    pub fn flush(self: *BufWriter) !void {
        var written:usize = 0;

        while (written < self.len) {
            const ptr = self.buf[written..self.len].ptr;
            const left = self.len - written;
            const rc = linux.write(self.fd, ptr, left);
            const err = linux.errno(rc);

            if (err == .INTR) continue;
            if (err != .SUCCESS) return error.WriteError;

            written += rc;
        }
        self.len = 0;
    }

    pub fn writeByte(self: *BufWriter, b: u8) !void {
        if (self.len == self.buf.len) {
            try self.flush();
        }

        self.buf[self.len] = b;
        self.len += 1;
    }
};

pub fn main(init: std.process.Init.Minimal) !void {
    // Generate binary
    // head -c 65536 /dev/urandom > input.bin

    // Build and check how Raw and Buffer mode works
    // zig build-exe rio_lab.zig -O ReleaseFast -femit-bin=rio_lab
    // strace -c ./rio_lab raw
    // cmp input.bin output.bin && echo "RAW OK"
    // strace -c ./rio_lab buf
    // cmp input.bin output.bin && echo "BUF OK"
    
    if (init.args.vector.len < 2) return error.MissingMode;
    const mode = std.mem.span(init.args.vector[1]);

    const in_rc = linux.open("stage1/w15-system-io/input.bin", .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(in_rc) != .SUCCESS) return error.OpenInputFailed;
    const in_fd: i32 = @intCast(in_rc);
    defer _ = linux.close(in_fd);
    
    const out_rc = linux.open(
        "stage1/w15-system-io/output.bin",
        .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true },
        0o644,
    );
    if (linux.errno(out_rc) != .SUCCESS) return error.OpenInputFailed;
    const out_fd: i32 = @intCast(out_rc);
    defer _ = linux.close(out_fd);

    if (std.mem.eql(u8, mode, "raw")) {
        var b: [1]u8 = undefined;
        while (true) {
            const n = linux.read(in_fd, &b, 1);
            if (linux.errno(n) != .SUCCESS) return error.ReadFailed;
            if (n == 0) break;
            const w = linux.write(out_fd, &b, 1);
            if (linux.errno(w) != .SUCCESS) return error.WriteFailed;
        }
    } else if (std.mem.eql(u8, mode, "buf")) {
        var reader = BufReader{ .fd = in_fd };
        var writer = BufWriter{ .fd = out_fd };
        while (try reader.readByte()) |b| {
            try writer.writeByte(b);
        }
        try writer.flush();
    } else {
        return error.UnknownMode;
    }
}
