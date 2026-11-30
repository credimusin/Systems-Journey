const std = @import("std");
const linux = std.os.linux;

pub fn main() !void {
    const open_rc = linux.open(
        "stage1/w15-system-io/redirect.txt",
        .{ .ACCMODE = .WRONLY, .CREAT = true, .TRUNC = true },
        0o644,
    );
    if (linux.errno(open_rc) != .SUCCESS) return error.OpenFailed;
    const file_fd: i32 = @intCast(open_rc);

    const dup_rc = linux.dup2(file_fd, 1);
    if (linux.errno(dup_rc) != .SUCCESS) return error.Dup2Failed;
    if (file_fd != 1) _ = linux.close(file_fd);

    const msg = "Hello via dup2! This went to redirect.txt instead of terminal.\n";
    const w_rc = linux.write(1, msg.ptr, msg.len);
    if (linux.errno(w_rc) != .SUCCESS) return error.WriteFailed;
}
