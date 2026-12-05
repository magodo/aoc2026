const std = @import("std");

const colors = [_]u8{ 'r', 'o', 'y', 'g', 'b', 'v' };

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const allocator = init.gpa;

    const file = try std.Io.Dir.cwd().openFile(io, "input.txt", .{});
    defer file.close(io);

    var buf: [64]u8 = undefined;
    var reader = file.reader(io, &buf);

    var lines = std.ArrayList([]const u8).empty;
    defer {
        for (lines.items) |line| {
            allocator.free(line);
        }
        lines.deinit(allocator);
    }

    while (try reader.interface.takeDelimiter('\n')) |line| {
        try lines.append(allocator, try allocator.dupe(u8, line));
    }

    var cnt: usize = 0;
    for (lines.items) |line| {
        cnt += try find(allocator, line);
    }

    std.debug.print("{d}\n", .{cnt});

    const line = try std.mem.join(allocator, "", lines.items);
    defer allocator.free(line);
    std.debug.print("{d}\n", .{try find(allocator, line)});
}

fn find(allocator: std.mem.Allocator, line: []const u8) !usize {
    blk: for (1..line.len + 1) |size| {
        const candidate = try allocator.dupe(u8, line[0..size]);
        defer allocator.free(candidate);

        var i = size;
        while (i <= line.len) : (i += size) {
            if (!match(candidate, line[i..(if (i + size > line.len) line.len else i + size)])) {
                continue :blk;
            }
        }
        return size;
    }
    return line.len;
}

fn match(src: []u8, dst: []const u8) bool {
    for (dst, 0..) |dst_c, i| {
        const src_c = src[i];
        if (dst_c == '?' or dst_c == src_c) {
            continue;
        }
        if (src_c == '?') {
            src[i] = dst_c;
            continue;
        }
        return false;
    }
    return true;
}
