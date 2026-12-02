const std = @import("std");

const num_threads = 4;
const iters = 1_000_000;

var bad_counter: usize = 0;
var good_counter = std.atomic.Value(usize).init(0);

fn worker(id: usize) void {
    const local: usize = id;

    std.debug.print(
        "worker {d} | tid={d} | stack=0x{x} | global=0x{x}\n",
        .{
            id,
            std.Thread.getCurrentId(),
            @intFromPtr(&local),
            @intFromPtr(&bad_counter),
        },
    );

    for (0..iters) |_| {
        bad_counter += 1;
        _ = good_counter.fetchAdd(1, .monotonic);
    }
}

pub fn main() !void {
    var threads: [num_threads]std.Thread = undefined;

    for (0..num_threads) |i| {
        threads[i] = try std.Thread.spawn(.{}, worker, .{i});
    }

    for (threads) |t| {
        t.join();
    }

    std.debug.print("expected:     {}\n", .{num_threads * iters});
    std.debug.print("bad counter:  {}\n", .{bad_counter});
    std.debug.print("good counter: {}\n", .{good_counter.load(.monotonic)});
    
}
