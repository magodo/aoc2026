const std = @import("std");

const Point = struct {
    x: usize,
    y: usize,
};

const KnownPoints = std.StringArrayHashMapUnmanaged(Point);

const Instruction = union(enum) {
    exact: struct { this: []const u8, point: Point },
    relative: struct { this: []const u8, dx: i32, dy: i32, key: []const u8 },
    between: struct { this: []const u8, key1: []const u8, key2: []const u8 },

    const Self = @This();

    const Result = struct { key: []const u8, point: Point };

    pub fn eval(self: Self, known_points: KnownPoints) ?Result {
        switch (self) {
            .exact => |v| {
                return .{ .key = v.this, .point = v.point };
            },
            .relative => |v| {
                if (known_points.get(v.key)) |base| {
                    return .{ .key = v.this, .point = .{ .x = @intCast(@as(i128, base.x) + v.dx), .y = @intCast(@as(i128, base.y) + v.dy) } };
                }
                if (known_points.get(v.this)) |base| {
                    return .{ .key = v.key, .point = .{ .x = @intCast(@as(i128, base.x) - v.dx), .y = @intCast(@as(i128, base.y) - v.dy) } };
                }
                return null;
            },
            .between => |v| {
                if (known_points.get(v.key1)) |p1| {
                    if (known_points.get(v.key2)) |p2| {
                        return .{ .key = v.this, .point = .{ .x = (p1.x + p2.x) / 2, .y = (p1.y + p2.y) / 2 } };
                    }
                }
                if (known_points.get(v.this)) |p0| {
                    if (known_points.get(v.key1)) |p1| {
                        return .{ .key = v.key2, .point = .{ .x = 2 * p0.x - p1.x, .y = 2 * p0.y - p1.y } };
                    }
                }
                if (known_points.get(v.this)) |p0| {
                    if (known_points.get(v.key2)) |p2| {
                        return .{ .key = v.key1, .point = .{ .x = 2 * p0.x - p2.x, .y = 2 * p0.y - p2.y } };
                    }
                }
                return null;
            },
        }
    }

    pub fn deinit(self: *Self, allocator: std.mem.Allocator) void {
        switch (self.*) {
            .exact => |v| {
                allocator.free(v.this);
                return;
            },
            .relative => |v| {
                allocator.free(v.this);
                allocator.free(v.key);
                return;
            },
            .between => |v| {
                allocator.free(v.this);
                allocator.free(v.key1);
                allocator.free(v.key2);
                return;
            },
        }
    }
};

const Instructions = struct {
    inner: std.ArrayList(Instruction),

    const Self = @This();

    pub const empty: Self = .{
        .inner = .empty,
    };

    pub fn deinit(self: *Self, allocator: std.mem.Allocator) void {
        for (self.inner.items) |*inst| {
            inst.deinit(allocator);
        }
        self.inner.deinit(allocator);
    }
};

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const allocator = init.gpa;

    const file = try std.Io.Dir.cwd().openFile(io, "input.txt", .{});
    defer file.close(io);

    var instructions = try getInstructions(allocator, io, file);
    defer instructions.deinit(allocator);

    var known_values: KnownPoints = .empty;
    defer known_values.deinit(allocator);

    var size: usize = 1;
    while (size != known_values.count()) {
        size = known_values.count();
        for (instructions.inner.items) |inst| {
            if (inst.eval(known_values)) |res| {
                try known_values.put(allocator, res.key, res.point);
            }
        }
    }

    std.debug.print("{any}\n", .{known_values.get("SHOVEL").?});
    std.debug.print("{any}\n", .{known_values.get("X").?});
}

fn getInstructions(allocator: std.mem.Allocator, io: std.Io, file: std.Io.File) !Instructions {
    var buf: [64]u8 = undefined;
    var reader = file.reader(io, &buf);
    var instructions: Instructions = .empty;
    errdefer instructions.deinit(allocator);

    while (try reader.interface.takeDelimiter('\n')) |line| {
        var it = std.mem.splitScalar(u8, line, ' ');
        const key = try allocator.dupe(u8, it.next().?);
        _ = it.next();
        const verb = it.next().?;
        if (std.mem.eql(u8, verb, "at")) {
            const coordinator = std.mem.cutScalar(u8, it.next().?, ',').?;
            const x = try std.fmt.parseInt(usize, coordinator.@"0", 10);
            const y = try std.fmt.parseInt(usize, coordinator.@"1", 10);
            try instructions.inner.append(allocator, .{ .exact = .{ .this = key, .point = .{ .x = x, .y = y } } });
            continue;
        } else if (std.mem.eql(u8, verb, "between")) {
            const key1 = try allocator.dupe(u8, it.next().?);
            _ = it.next();
            const key2 = try allocator.dupe(u8, it.next().?);
            try instructions.inner.append(allocator, .{ .between = .{ .this = key, .key1 = key1, .key2 = key2 } });
            continue;
        }
        // relative
        const delta = std.mem.cutScalar(u8, verb, ',').?;
        const dx = try std.fmt.parseInt(i32, delta.@"0", 10);
        const dy = try std.fmt.parseInt(i32, delta.@"1", 10);
        _ = it.next();
        try instructions.inner.append(allocator, .{ .relative = .{ .this = key, .dx = dx, .dy = dy, .key = try allocator.dupe(u8, it.next().?) } });
    }

    return instructions;
}
