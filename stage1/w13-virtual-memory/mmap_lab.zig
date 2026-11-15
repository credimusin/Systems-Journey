const std = @import("std");
const linux = std.os.linux;

pub fn main() !void {
    const file_path = "stage1/w13-virtual-memory/maps_lab.zig";

    const fd_rc = linux.open(file_path, .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(fd_rc) != .SUCCESS) return error.OpenFailed;

    const fd: i32 = @intCast(fd_rc);
    defer _ = linux.close(fd);

    const file_size = linux.lseek(fd, 0, 2);
    _ = linux.lseek(fd, 0, 0);

    const map_rc = linux.mmap(null, file_size, .{ .READ = true }, .{ .TYPE = .PRIVATE }, fd, 0);
    if (linux.errno(map_rc) != .SUCCESS) return error.MmapFailed;

    const ptr: [*]const u8 = @ptrFromInt(map_rc);
    defer _ = linux.munmap(ptr, file_size);

    std.debug.print("\nMMAP LAB\n", .{});
    std.debug.print("File size : {d} bytes\n", .{file_size});
    std.debug.print("Mapped at : 0x{x}\n", .{@intFromPtr(ptr)});
    std.debug.print("Content preview (first 35b):\n{s}\n", .{ptr[0..35]});

    std.debug.print("\n /proc/self/maps entry for our file\n", .{});

    const maps_rc = linux.open("/proc/self/maps", .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(maps_rc) != .SUCCESS) return error.OpenMapsFailed;

    const maps_fd:i32 = @intCast(maps_rc);
    defer _ = linux.close(maps_fd);

    var buf: [4096]u8 = undefined;
    while (true) {
        const n = linux.read(maps_fd, &buf, buf.len);
        if (linux.errno(n) != .SUCCESS) return error.ReadFailed;
        if (n == 0) break;

        var it = std.mem.splitScalar(u8, buf[0..n], '\n');
        while (it.next()) |line| {
            if (std.mem.indexOf(u8, line, "maps_lab.zig") != null) {
                std.debug.print("Found in maps: {s}\n", .{line});
            }
        }
    }
    
 }
