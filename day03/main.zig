const std = @import("std");

pub fn main(init: std.process.Init) !void {
    const gpa = init.gpa;
    const content = try std.Io.Dir.cwd().readFileAlloc(init.io, "input.txt", gpa, .unlimited);
    defer gpa.free(content);

    const col = std.mem.findScalar(u8, content, '\n').? + 1;
    const row = content.len / col;

    std.debug.print("col={d}, row={d}\n", .{ col, row });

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
