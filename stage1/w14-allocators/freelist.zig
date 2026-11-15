const std = @import("std");
const Allocator = std.mem.Allocator;
const Alignment = std.mem.Alignment;

const FreeNode = struct {
    size: usize,
    next: ?*FreeNode,
};

pub const FreeListAllocator = struct {
    head: ?*FreeNode,

    pub fn init(buffer: []align(16) u8) FreeListAllocator {
        const usable_len = Alignment.@"16".backward(buffer.len);
        if (usable_len < @sizeOf(FreeNode)) return .{ .head = null };

        const first: *FreeNode = @ptrCast(buffer.ptr);
        first.* = .{ .size = usable_len, .next = null };
        return .{ .head = first };
    }

    pub fn allocator(self: *FreeListAllocator) Allocator {
        return .{ .ptr = self, .vtable = &vtable };
    }

    const vtable: Allocator.VTable = .{
        .alloc = alloc,
        .resize = Allocator.noResize,
        .remap = Allocator.noRemap,
        .free = free,
    };

    fn alloc(
        ctx: *anyopaque,
        len: usize,
        alignment: Alignment,
        ret_addr: usize,
    ) ?[*]u8 {
        _ = ret_addr;
        if (alignment.toByteUnits() > 16) return null;

        const self: *FreeListAllocator = @ptrCast(@alignCast(ctx));
        const needed = Alignment.@"16".forward(@max(len, @sizeOf(FreeNode)));

        var prev: ?*FreeNode = null;
        var curr = self.head;

        while (curr) |node| {
            if (node.size >= needed) {
                if (node.size - needed >= @sizeOf(FreeNode)) {
                    node.size -= needed;
                    return @ptrFromInt(@intFromPtr(node) + node.size);
                } else {
                    if (prev != null) {
                        prev.?.next = node.next;
                    } else {
                        self.head = node.next;
                    }
                    return @ptrCast(node);
                }
            }
            prev = node;
            curr = node.next;
        }
        return null;
    }

    fn free(
        ctx: *anyopaque,
        memory: []u8,
        alignment: Alignment,
        ret_addr: usize,
    ) void {
        _ = alignment;
        _ = ret_addr;
        if (memory.len == 0) return;

        const self: *FreeListAllocator = @ptrCast(@alignCast(ctx));
        const freed_size = Alignment.@"16".forward(@max(memory.len, @sizeOf(FreeNode)));
        const node: *FreeNode = @ptrCast(@alignCast(memory.ptr));
        node.size = freed_size;

        var prev: ?*FreeNode = null;
        var curr = self.head;

        while (curr) |c| : (curr = c.next) {
            if (@intFromPtr(c) > @intFromPtr(node)) break;
            prev = c;
        }

        node.next = curr;
        if (prev != null) {
            prev.?.next = node;
        } else {
            self.head = node;
        }

        if (curr != null and @intFromPtr(node) + node.size == @intFromPtr(curr.?)) {
            node.size += curr.?.size;
            node.next = curr.?.next;
        }
        if (prev != null and @intFromPtr(prev.?) + prev.?.size == @intFromPtr(node)) {
            prev.?.size += node.size;
            prev.?.next = node.next;
        }
    }
};

test "freelist alloc basic" {
    var buf: [256]u8 align(16) = undefined;
    var fl = FreeListAllocator.init(&buf);
    const a = fl.allocator();

    const p1 = try a.create(u64);
    const p2 = try a.alloc(u8, 64);

    p1.* = 42;
    p2[0] = 1;

    try std.testing.expectError(error.OutOfMemory, a.alloc(u8, 300));
}

test "freelist free and coalescing" {
    var buf: [256]u8 align(16) = undefined;
    var fl = FreeListAllocator.init(&buf);
    const a = fl.allocator();

    const b1 = try a.alloc(u8, 128);
    const b2 = try a.alloc(u8, 128);
    
    a.free(b2);
    a.free(b1);

    const big = try a.alloc(u8, 256);
    big[0] = 7;

    try std.testing.expect(fl.head == null);

    a.free(big);
    try std.testing.expectEqual(@as(usize, 256), fl.head.?.size);
    try std.testing.expect(fl.head.?.next == null);
}
