const std = @import("std");
const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;

pub const BumpAllocator = struct {
    buffer: []u8,
    offset: usize = 0,

    pub fn allocator(self: *BumpAllocator) Allocator {
        return .{
            .ptr = self,
            .vtable = &vtable,
        };
    }

    pub fn reset(self: *BumpAllocator) void {
        self.offset = 0;
    }

    const vtable: Allocator.VTable = .{
        .alloc = alloc,
        .resize = Allocator.noResize,
        .remap = Allocator.noRemap,
        .free = Allocator.noFree,
    };

    fn alloc(
        ctx: *anyopaque,
        len: usize,
        aligment: Alignment,
        ret_addr: usize,
    ) ?[*]u8 {

        _ = ret_addr;
        const self: *BumpAllocator = @ptrCast(@alignCast(ctx));

        const base_addr = @intFromPtr(self.buffer.ptr) + self.offset;
        const aligned_addr = aligment.forward(base_addr);
        const padding = aligned_addr - base_addr;
        const remaining = self.buffer.len - self.offset;

        if (padding > remaining or len > remaining - padding) return null;
        
        self.offset += padding + len;
        return @ptrFromInt(aligned_addr);
    }
};

test "bump allocator basic and alignment" {
    var buf: [256]u8 = undefined;
    var bump = BumpAllocator{ .buffer = &buf };
    const a = bump.allocator();

    const p1 = try a.create(u8);
    const p2 = try a.create(u128);

    p1.* = 42;
    p2.* = 254;
    
    // try std.testing.expect(@intFromPtr(p1) % 16 == 0);
    try std.testing.expect(@intFromPtr(p2) % 16 == 0);

    try std.testing.expectError(error.OutOfMemory, a.alloc(u8, 300));

    bump.reset();

    _ = try a.alloc(u8, 200);
}
