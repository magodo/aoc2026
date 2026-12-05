const std = @import("std");

const Type = enum {
    number,
    mul,
    div,
    backspace,
    oct,
    replace,
};

const Mutater = struct {
    val: ?u8,
    src: ?u8, // only for replace
    typ: Type,
    allocator: std.mem.Allocator,

    fn mutate(self: Mutater, data: *std.ArrayList(u8)) !void {
        switch (self.typ) {
            .number => {
                if (data.items.len == 1 and data.items[0] == '0') {
                    data.items[0] = self.val.?;
                } else {
                    try data.append(self.allocator, self.val.?);
                }
            },
            .mul => {
                const val = try std.fmt.parseInt(i64, data.items, 10) * (self.val.? - '0');
                var buf: [128]u8 = undefined;
                const result = try std.mem.print(&buf, "{d}", .{val});

                try self.resetData(data, result);
            },
            .div => {
                const val: i64 = @divFloor(try std.fmt.parseInt(i64, data.items, 10), self.val.? - '0');
                var buf: [128]u8 = undefined;
                const result = try std.mem.print(&buf, "{d}", .{val});

                try self.resetData(data, result);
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

                try self.resetData(data, result);
            },
            .replace => {
                for (data.items) |*c| {
                    if (c.* == self.src.?) {
                        c.* = self.val.?;
                    }
                }
            },
        }
    }

    fn resetData(self: Mutater, data: *std.ArrayList(u8), val: []const u8) !void {
        data.deinit(self.allocator);
        var q: std.ArrayList(u8) = .empty;
        try q.appendSlice(self.allocator, val);
        data.* = q;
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
            try mutaters.append(allocator, Mutater{ .val = seg[idx + 2], .src = seg[idx - 1], .allocator = allocator, .typ = .replace });
            continue;
        }
        if (std.mem.find(u8, seg, "bksp")) |_| {
            try mutaters.append(allocator, Mutater{ .val = null, .src = null, .allocator = allocator, .typ = .backspace });
            continue;
        }
        if (std.mem.find(u8, seg, "oct")) |_| {
            try mutaters.append(allocator, Mutater{ .val = null, .src = null, .allocator = allocator, .typ = .oct });
            continue;
        }
        if (std.mem.find(u8, seg, "*")) |idx| {
            try mutaters.append(allocator, Mutater{ .val = seg[idx + 1], .src = null, .allocator = allocator, .typ = .mul });
            continue;
        }
        if (std.mem.find(u8, seg, "/")) |idx| {
            try mutaters.append(allocator, Mutater{ .val = seg[idx + 1], .src = null, .allocator = allocator, .typ = .div });
            continue;
        }

        // number
        try mutaters.append(allocator, Mutater{ .val = seg[1], .src = null, .allocator = allocator, .typ = .number });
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
        try m1.mutate(&result);

        for (mutaters.items) |m2| {
            var result2 = try result.clone(allocator);
            defer result2.deinit(allocator);
            try m2.mutate(&result2);
            for (mutaters.items) |m3| {
                var result3 = try result2.clone(allocator);
                defer result3.deinit(allocator);
                try m3.mutate(&result3);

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
    var results: std.AutoHashMapUnmanaged(i64, void) = .empty;
    defer results.deinit(allocator);

    var data: std.ArrayList(u8) = .empty;
    defer data.deinit(allocator);
    try data.appendSlice(allocator, &.{'0'});

    try callMutaters(allocator, &results, mutaters, data, mutaters.items.len);
    var sum: i64 = 0;
    var it = results.keyIterator();
    while (it.next()) |v| {
        sum += v.*;
    }
    std.debug.print("{any}\n", .{sum});
}

fn callMutaters(allocator: std.mem.Allocator, set: *std.AutoHashMapUnmanaged(i64, void), mutaters: std.ArrayList(Mutater), data: std.ArrayList(u8), remain: usize) !void {
    if (remain == 0) {
        const val = try std.fmt.parseInt(i64, data.items, 10);
        try set.put(allocator, val, {});
        return;
    }

    for (mutaters.items) |m| {
        var data_clone = try data.clone(allocator);
        defer data_clone.deinit(allocator);

        var data_clone2 = try data.clone(allocator);
        defer data_clone2.deinit(allocator);

        try m.mutate(&data_clone);

        if (data_clone.items.len > 4) {
            try callMutaters(allocator, set, mutaters, data_clone2, remain - 1);
        } else {
            try callMutaters(allocator, set, mutaters, data_clone, remain - 1);
        }
    }
}
