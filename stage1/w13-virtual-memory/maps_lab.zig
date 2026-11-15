const std = @import("std");
const linux = std.os.linux;

var global_data: u32 = 0xCAFEBABE;
var global_bss: u32 = 0;

pub fn main() !void {
    var stack_val: u32 = 42;
    std.mem.doNotOptimizeAway(&stack_val);

    const heap_mem = try std.heap.page_allocator.alloc(u8, 4096);
    defer std.heap.page_allocator.free(heap_mem);

    std.debug.print("\n Variable Addresses \n", .{});
    std.debug.print("Code  (.text) : 0x{x}\n", .{@intFromPtr(&main)});
    std.debug.print("Data  (.data) : 0x{x}\n", .{@intFromPtr(&global_data)});
    std.debug.print("BSS   (.bss)  : 0x{x}\n", .{@intFromPtr(&global_bss)});
    std.debug.print("Heap  (mmap)  : 0x{x}\n", .{@intFromPtr(heap_mem.ptr)});
    std.debug.print("Stack         : 0x{x}\n", .{@intFromPtr(&stack_val)});
    std.debug.print("\n /proc/self/maps \n", .{});

    const fd_rc = linux.open("/proc/self/maps", .{ .ACCMODE = .RDONLY }, 0);
    if (linux.errno(fd_rc) != .SUCCESS) return error.OpenFailed;

    const fd:i32 = @intCast(fd_rc);
    defer _ = linux.close(fd);

    var buf: [4096]u8 = undefined;
    while (true) {
        const read_rc = linux.read(fd, &buf, buf.len);
        if (linux.errno(read_rc) != .SUCCESS) return error.ReadFailed;
        if (read_rc == 0) break;

        std.debug.print("{s}", .{buf[0..read_rc]});
    }
}
