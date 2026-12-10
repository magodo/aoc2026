const std = @import("std");

const start = 100000000001485;
const length = 16;
const input = "qkftmdcw";

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;

    // L(n) = L(n-1) + n     n > 0
    //
    // L(n) = L0 + 1+...+n = L0 + (n**2+n)/2
    //
    // L(n) = (n-1) + 2n + gap
    //
    //
    //    0         2N-2               2N-1+gap
    //           N                        N
    //         +----+                   +----+
    //         v    v                   v    v
    // 6  asdflasjdflajsfasdfadlsfkjasdlfjasdf
    //    ^    ^    ^                   ^
    //    +----+ x  +-------------------+ x'
    //      N                gap
    //
    //
    //   x' = 2N-1 -(x - (2N-1+gap))

    // Find the N
    var n: usize = 0;
    for (1..start) |i| {
        if ((input.len + (i * i + i) / 2) > start + length) {
            n = i;
            break;
        }
    }

    const l = input.len + (n * n + n) / 2;
    const gap = l - 3 * n + 1;
    const x = (2 * n - 1) - (start - 1 + length - (2 * n - 1 + gap));

    std.debug.print("{any}\n", .{start + length - 2 > gap + 2 * n - 1});
    //std.debug.print("{d} {d} {d} {d}\n", .{ n, l, gap, x });

    var content = try expandToLength(allocator, input, x);
    defer content.deinit(allocator);

    const result = try allocator.dupe(u8, content.items[x .. x + length]);
    defer allocator.free(result);
    std.mem.reverse(u8, result);
    std.debug.print("{s}\n", .{result});
}

fn expandToLength(allocator: std.mem.Allocator, in: []const u8, size: usize) !std.ArrayList(u8) {
    var content: std.ArrayList(u8) = .empty;
    try content.appendSlice(allocator, in);

    var i: usize = 0;
    while (content.items.len < size) {
        const temp = try allocator.dupe(u8, content.items[i .. 2 * i + 1]);
        std.mem.reverse(u8, temp);
        try content.appendSlice(allocator, temp);
        allocator.free(temp);
        i += 1;
    }

    return content;
}
