const std = @import("std");

const Type = enum {
    number,
    mul,
    div,
    backspace,
    oct,
    replace,
};

const Mutater = union(enum) {
    number: u8,
    mul: u8,
    div: u8,
    backspace,
    oct,
    replace: struct { src: u8, dst: u8 },

    fn mutate(self: Mutater, allocator: std.mem.Allocator, data: *std.ArrayList(u8)) !void {
        switch (self) {
            .number => |value| {
                if (data.items.len == 1 and data.items[0] == '0') {
                    data.items[0] = value;
                } else {
                    try data.append(allocator, value);
                }
            },
            .mul => |value| {
                const val = try std.fmt.parseInt(i64, data.items, 10) * (value - '0');
                var buf: [128]u8 = undefined;
                const result = try std.mem.print(&buf, "{d}", .{val});

                try self.resetData(allocator, data, result);
            },
            .div => |value| {
                const val: i64 = @divFloor(try std.fmt.parseInt(i64, data.items, 10), value - '0');
                var buf: [128]u8 = undefined;
                const result = try std.mem.print(&buf, "{d}", .{val});

                try self.resetData(allocator, data, result);
            },
            .backspace => {
                if (data.items.len == 1) {
                    data.items[0] = '0';
                } else {
                    _ = data.pop();
                }
            },
            .oct => {
                const val = try std.fmt.parseInt(i64, data.items, 10);
                var buf: [128]u8 = undefined;
                const result = try std.mem.print(&buf, "{o}", .{val});

                try self.resetData(allocator, data, result);
            },
            .replace => |r| {
                for (data.items) |*c| {
                    if (c.* == r.src) {
                        c.* = r.dst;
                    }
                }
            },
        }
    }

    fn resetData(_: Mutater, allocator: std.mem.Allocator, data: *std.ArrayList(u8), val: []const u8) !void {
        data.clearAndFree(allocator);
        try data.appendSlice(allocator, val);
    }
};

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const allocator = init.gpa;
    const content = try std.Io.Dir.cwd().readFileAlloc(io, "input.txt", allocator, .unlimited);
    defer allocator.free(content);

    var mutaters: std.ArrayList(Mutater) = .empty;
    defer mutaters.deinit(allocator);

    var it = std.mem.splitScalar(u8, content, ' ');
    while (it.next()) |seg| {
        if (std.mem.find(u8, seg, "->")) |idx| {
            try mutaters.append(allocator, .{ .replace = .{ .src = seg[idx - 1], .dst = seg[idx + 2] } });
            continue;
        }
        if (std.mem.find(u8, seg, "bksp")) |_| {
            try mutaters.append(allocator, .{ .backspace = {} });
            continue;
        }
        if (std.mem.find(u8, seg, "oct")) |_| {
            try mutaters.append(allocator, .{ .oct = {} });
            continue;
        }
        if (std.mem.find(u8, seg, "*")) |idx| {
            try mutaters.append(allocator, .{ .mul = seg[idx + 1] });
            continue;
        }
        if (std.mem.find(u8, seg, "/")) |idx| {
            try mutaters.append(allocator, .{ .div = seg[idx + 1] });
            continue;
        }

        // number
        try mutaters.append(allocator, .{ .number = seg[1] });
    }

    try part1(allocator, mutaters);
    try part2(allocator, mutaters);
}

fn part1(allocator: std.mem.Allocator, mutaters: std.ArrayList(Mutater)) !void {
    var results: std.AutoHashMapUnmanaged(i64, void) = .empty;
    defer results.deinit(allocator);

    for (mutaters.items) |m1| {
        var result: std.ArrayList(u8) = .empty;
        defer result.deinit(allocator);
        try result.appendSlice(allocator, &.{'0'});
        try m1.mutate(allocator, &result);

        for (mutaters.items) |m2| {
            var result2 = try result.clone(allocator);
            defer result2.deinit(allocator);
            try m2.mutate(allocator, &result2);
            for (mutaters.items) |m3| {
                var result3 = try result2.clone(allocator);
                defer result3.deinit(allocator);
                try m3.mutate(allocator, &result3);

                const val = try std.fmt.parseInt(i64, result3.items, 10);
                try results.put(allocator, val, {});
            }
        }
    }

    var sum: i64 = 0;
    var it = results.keyIterator();
    while (it.next()) |v| {
        sum += v.*;
    }
    std.debug.print("{any}\n", .{sum});
}

fn part2(allocator: std.mem.Allocator, mutaters: std.ArrayList(Mutater)) !void {
    const Inner = std.AutoHashMapUnmanaged(usize, i64);
    const Outer = std.AutoHashMapUnmanaged(i64, Inner);

    var map: Outer = .empty;
    defer {
        var it = map.valueIterator();
        while (it.next()) |inner| inner.deinit(allocator);
        map.deinit(allocator);
    }

    const gop = try map.getOrPut(allocator, 0);
    gop.value_ptr.* = .empty;

    while (true) {
        const old_size = map.count();

        // Update map
        const keys = try allocator.alloc(i64, map.count());
        defer allocator.free(keys);
        var it = map.keyIterator();
        for (keys) |*k| k.* = it.next().?.*;

        for (keys) |k| {
            for (mutaters.items, 0..) |m, i| {
                const inner = map.getPtr(k).?;
                if (inner.contains(i)) {
                    continue;
                }
                const nval = try callMutate(allocator, m, k);
                if (nval > 9999) {
                    continue;
                }

                // cache the mutated value
                try inner.put(allocator, i, nval);

                // add the new value to the outer map if not exists
                const gop2 = try map.getOrPut(allocator, nval);
                if (!gop2.found_existing) gop2.value_ptr.* = .empty;
            }
        }

        if (old_size == map.count()) {
            break;
        }
    }

    var sum: i64 = 0;
    var it = map.keyIterator();
    while (it.next()) |v| {
        sum += v.*;
    }
    std.debug.print("{any}\n", .{sum});
}

fn callMutate(allocator: std.mem.Allocator, m: Mutater, input: i64) !i64 {
    var buf: [128]u8 = undefined;
    var data: std.ArrayList(u8) = .empty;
    defer data.deinit(allocator);
    try data.appendSlice(allocator, try std.mem.print(&buf, "{d}", .{input}));
    try m.mutate(allocator, &data);
    return try std.fmt.parseInt(i64, data.items, 10);
}
