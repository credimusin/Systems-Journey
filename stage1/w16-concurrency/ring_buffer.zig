const std = @import("std");

const BoundedQueue = struct {
    buf: [8]usize = undefined,
    head: usize = 0,
    tail: usize = 0,
    count: usize = 0,
    mutex: std.Io.Mutex = .init,
    not_full: std.Io.Condition = .init,
    not_empty: std.Io.Condition = .init,

    pub fn push(self: *BoundedQueue, io: std.Io, item: usize) void {
        self.mutex.lockUncancelable(io);
        defer self.mutex.unlock(io);
        
        while (self.count == self.buf.len) {
            self.not_full.waitUncancelable(io, &self.mutex);
        }
        
        self.buf[self.tail] = item;
        self.tail = (self.tail + 1) % self.buf.len;
        self.count += 1;

        self.not_empty.signal(io);
    }

    pub fn pop(self: *BoundedQueue, io: std.Io) usize {
        self.mutex.lockUncancelable(io);
        defer self.mutex.unlock(io);
        
        while (self.count == 0) {
            self.not_empty.waitUncancelable(io, &self.mutex);
        }
        
        const item = self.buf[self.head];
        self.head = (self.head + 1) % self.buf.len;
        self.count -= 1;

        self.not_full.signal(io);

        return item;
    }
};

fn producer(q: *BoundedQueue, io: std.Io) void {
    for (1..10_001) |val| {
        q.push(io, val);
    }
}

fn consumer(q: *BoundedQueue, io: std.Io, total: *std.atomic.Value(usize)) void {
    var local_sum: usize = 0;
    for (1..10_001) |_| {
        local_sum += q.pop(io);
    }
    _ = total.fetchAdd(local_sum, .monotonic);
}

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    var queue: BoundedQueue = .{};
    var total_sum = std.atomic.Value(usize).init(0);

    var threads: [4]std.Thread = undefined;

    for (0..2) |i| {
        threads[i] = try std.Thread.spawn(.{}, producer, .{&queue, io});
    }
    
    for (2..4) |i| {
        threads[i] = try std.Thread.spawn(.{}, consumer, .{&queue, io, &total_sum});
    }

    for (threads) |t| {
        t.join();
    }

    std.debug.print("expected:  {}\n", .{2 * (10_000 * 10_001 / 2)});
    std.debug.print("total_sum: {}\n", .{total_sum.load(.monotonic)});
    std.debug.print("queue:     {}\n", .{queue.count});
}

