const std = @import("std");

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const content = try std.Io.Dir.cwd().readFileAlloc(init.io, "input.txt", gpa, .unlimited);
    defer gpa.free(content);

    try part1(content);
    try part2(gpa, content);
}

fn part1(content: []const u8) !void {
    const col = std.mem.findScalar(u8, content, '\n').? + 1;
    const row = content.len / col;

    var cnt: i64 = 0;
    for (0..row) |y| {
        for (0..col - 1) |x| {
            const top_left_offset = x + y * col;
            if (content[top_left_offset] != '#') {
                continue;
            }

            // find the next to right
            for (top_left_offset..(y + 1) * col - 1) |top_right_offset| {
                const gap = top_right_offset - top_left_offset;
                if (gap == 0) {
                    continue;
                }
                if (content[top_right_offset] == '#') {
                    const bottom_left_offset = top_left_offset + col * gap;
                    const bottom_right_offset = top_right_offset + col * gap;
                    if (bottom_left_offset <= content.len and bottom_right_offset <= content.len and content[bottom_left_offset] == '#' and content[bottom_right_offset] == '#') {
                        cnt += 1;
                    }
                }
            }
        }
    }
    std.debug.print("count={d}\n", .{cnt});
}

fn part2(allocator: std.mem.Allocator, content: []const u8) !void {
    const col = std.mem.findScalar(u8, content, '\n').?;
    const row = content.len / (col + 1);

    const grid = try allocator.alloc(u8, col * row);
    defer allocator.free(grid);

    var i: usize = 0;
    for (content) |b| {
        if (b == '\n') {
            continue;
        }
        grid[i] = b;
        i += 1;
    }

    var cnt: i64 = 0;

    // Given current (x, y), we scan to the (row, col) incrementally for the righ top corner,
    // assuming at (x+dx, y+dy).
    // The other two vertexes are at:
    // - Bottom right: (x+dx-dy, y+dy+dx)
    // - Bottom left: (x-dy, y+dx)
    for (0..row) |y1| {
        for (0..col) |x1| {
            if (grid[x1 + y1 * col] != '#') {
                continue;
            }
            for (y1..row) |y2| {
                for (x1 + 1..col) |x2| {
                    if (grid[x2 + y2 * col] != '#') {
                        continue;
                    }

                    const dx = x2 - x1;
                    const dy = y2 - y1;

                    // Bottom right
                    const x3 = @as(i128, x1) + dx - dy;
                    const y3 = @as(i128, y1) + dy + dx;
                    if (x3 < 0 or x3 >= col) {
                        continue;
                    }
                    if (y3 < 0 or y3 >= row) {
                        continue;
                    }
                    if (grid[@intCast(x3 + y3 * col)] != '#') {
                        continue;
                    }

                    // Bottom left
                    const x4 = @as(i128, x1) - dy;
                    const y4 = @as(i128, y1) + dx;
                    if (x4 < 0 or x4 >= col) {
                        continue;
                    }
                    if (y4 < 0 or y4 >= row) {
                        continue;
                    }
                    if (grid[@intCast(x4 + y4 * col)] != '#') {
                        continue;
                    }
                    cnt += 1;
                }
            }
        }
    }
    std.debug.print("count={d}\n", .{cnt});
}
