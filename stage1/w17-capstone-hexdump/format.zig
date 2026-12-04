const std = @import("std");

const hex_digits = "0123456789abcdef";

fn writeHex8(value: usize, dst: *[8]u8) void {
    for (0..8) |i| {
        const shift: u6 = @intCast((7 - i) * 4);
        dst[i] = hex_digits[(value >> shift) & 0x0f];
    }
}

pub fn formatOffset(offset: usize, out: *[9]u8) []const u8 {
    writeHex8(offset, out[0..8]);
    out[8] = '\n';
    
    return out[0..9];
}

pub fn formatLine(offset: usize, chunk: []const u8, out: *[80]u8) []const u8 {
    std.debug.assert(chunk.len <= 16);
    var pos: usize = 0;

    writeHex8(offset, out[0..8]);
    pos = 8;
    out[pos] = ' ';
    out[pos + 1] = ' ';
    pos += 2;

    for (0..16) |i| {
        if (i == 8) {
            out[pos] = ' ';
            pos += 1;
        }
        if (i < chunk.len) {
            const b = chunk[i];
            out[pos]= hex_digits[b >> 4];
            out[pos + 1] = hex_digits[b & 0x0f];
            out[pos + 2] = ' ';
            pos += 3;
        } else {
            out[pos]= ' ';
            out[pos + 1] = ' ';
            out[pos + 2] = ' ';
            pos += 3;
        }
    }

    out[pos] = ' ';
    out[pos + 1] = '|';
    pos += 2;

    for (chunk) |b| {
        if (b >= 0x20 and b <= 0x7e) {
            out[pos] = b;
        } else {
            out[pos] = '.';
        }
        pos += 1;
    }
    
    out[pos] = '|';
    out[pos + 1] = '\n';
    pos += 2;

    return out[0..pos];
}

test "short line matches hexdump -C" {
    var buf: [80]u8 = undefined;
    const line = formatLine(0, "Hello, Zig!\n", &buf);
    try std.testing.expectEqualStrings("00000000  48 65 6c 6c 6f 2c 20 5a  69 67 21 0a              |Hello, Zig!.|\n", line);
}

test "full 16-byte line and final offset" {
    var buf: [80]u8 = undefined;
    const data = [_]u8{ 0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 'A', 'B', 'C', 'D', 'E', 'F', 0x7e, 0x7f };
    const line = formatLine(0x10, &data, &buf);
    try std.testing.expectEqualStrings("00000010  00 01 02 03 04 05 06 07  41 42 43 44 45 46 7e 7f  |........ABCDEF~.|\n", line);

    var off_buf: [9]u8 = undefined;
    try std.testing.expectEqualStrings("0000000c\n", formatOffset(12, &off_buf));
}
