const std = @import("std");

fn indexOf(k: u8) ?i8 {
    return switch (k) {
        'r' => 0,
        'o' => 1,
        'y' => 2,
        'g' => 3,
        'b' => 4,
        'v' => 5,
        else => null,
    };
}

fn diff(k1: u8, k2: u8) i8 {
    var d = indexOf(k2).? - indexOf(k1).?;
    if (d <= 0) {
        d += 6;
    }
    return d;
}

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const content = try std.Io.Dir.cwd().readFileAlloc(init.io, "input.txt", gpa, .unlimited);
    defer gpa.free(content);

    p1(content);
    p2(content);
}

pub fn p1(content: []const u8) void {
    var sum: i64 = 1;
    for (content, 0..) |b, i| {
        if (i == content.len - 2) {
            break;
        }
        sum += @intCast(diff(b, content[i + 1]));
    }
    std.debug.print("{d}\n\n", .{sum});
}

pub fn p2(content: []const u8) void {
    var cnts: [6]i64 = @splat(0);

    for (content) |b| {
        const idx: usize = @intCast(indexOf(b) orelse break);
        cnts[idx] += 1;
    }

    var sum: i64 = 0;
    sum += cnts[0] * 6;
    var i: usize = 5;
    var reduce: i8 = 0;
    while (i > 0) : (i -= 1) {
        std.debug.print("{d}\n", .{sum});
        if (cnts[i] == 0) {
            reduce += 1;
            continue;
        } else {
            sum += 5 - reduce;
            reduce = 0;
            sum += (cnts[i] - 1) * 6;
        }
    }

    std.debug.print("{d}\n", .{sum});
}
