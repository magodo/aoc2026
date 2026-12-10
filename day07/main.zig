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

extern "c" fn dgelsy_(
    m: *const c_int,
    n: *const c_int,
    nrhs: *const c_int,
    a: [*]f64,
    lda: *const c_int,
    b: [*]f64,
    ldb: *const c_int,
    jpvt: [*]c_int,
    rcond: *const f64,
    rank: *c_int,
    work: [*]f64,
    lwork: *const c_int,
    info: *c_int,
) void;

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const allocator = init.gpa;

    const file = try std.Io.Dir.cwd().openFile(io, "input.txt", .{});
    defer file.close(io);

    var instructions = try getInstructions(allocator, io, file);
    defer instructions.deinit(allocator);

    var known_values = try solveWithLapack(allocator, instructions);
    defer known_values.deinit(allocator);

    std.debug.print("{any}\n", .{known_values.get("SHOVEL").?});
    std.debug.print("{any}\n", .{known_values.get("X").?});
}

fn solveWithLapack(allocator: std.mem.Allocator, instructions: Instructions) !KnownPoints {
    var var_names: std.StringArrayHashMapUnmanaged(void) = .empty;
    defer var_names.deinit(allocator);

    for (instructions.inner.items) |inst| {
        switch (inst) {
            .exact => |v| _ = try var_names.getOrPut(allocator, v.this),
            .relative => |v| {
                _ = try var_names.getOrPut(allocator, v.this);
                _ = try var_names.getOrPut(allocator, v.key);
            },
            .between => |v| {
                _ = try var_names.getOrPut(allocator, v.this);
                _ = try var_names.getOrPut(allocator, v.key1);
                _ = try var_names.getOrPut(allocator, v.key2);
            },
        }
    }

    const m: usize = instructions.inner.items.len;
    const n: usize = var_names.count();
    const nrhs: usize = 2;
    const ldb: usize = @max(m, n);

    const a = try allocator.alloc(f64, m * n);
    defer allocator.free(a);
    @memset(a, 0);

    const b = try allocator.alloc(f64, ldb * nrhs);
    defer allocator.free(b);
    @memset(b, 0);

    // Build column-major A and B for A * X = B
    for (instructions.inner.items, 0..) |inst, row| {
        switch (inst) {
            .exact => |v| {
                const c0 = var_names.getIndex(v.this).?;
                a[row + c0 * m] += 1;
                b[row] = @floatFromInt(v.point.x);
                b[row + ldb] = @floatFromInt(v.point.y);
            },
            .relative => |v| {
                const c0 = var_names.getIndex(v.this).?;
                const c1 = var_names.getIndex(v.key).?;
                a[row + c0 * m] += 1;
                a[row + c1 * m] -= 1;
                b[row] = @floatFromInt(v.dx);
                b[row + ldb] = @floatFromInt(v.dy);
            },
            .between => |v| {
                const c0 = var_names.getIndex(v.this).?;
                const c1 = var_names.getIndex(v.key1).?;
                const c2 = var_names.getIndex(v.key2).?;
                a[row + c0 * m] += 2;
                a[row + c1 * m] -= 1;
                a[row + c2 * m] -= 1;
            },
        }
    }

    const jpvt = try allocator.alloc(c_int, n);
    defer allocator.free(jpvt);
    @memset(jpvt, 0);

    const m_c: c_int = @intCast(m);
    const n_c: c_int = @intCast(n);
    const nrhs_c: c_int = @intCast(nrhs);
    const lda_c: c_int = m_c;
    const ldb_c: c_int = @intCast(ldb);
    const rcond: f64 = 1e-12;
    var rank: c_int = 0;
    var info: c_int = 0;

    // Workspace query
    var work_query: [1]f64 = undefined;
    var lwork: c_int = -1;
    dgelsy_(&m_c, &n_c, &nrhs_c, a.ptr, &lda_c, b.ptr, &ldb_c, jpvt.ptr, &rcond, &rank, &work_query, &lwork, &info);
    if (info != 0) return error.LapackFailed;

    lwork = @intFromFloat(work_query[0]);
    const work = try allocator.alloc(f64, @intCast(lwork));
    defer allocator.free(work);

    dgelsy_(&m_c, &n_c, &nrhs_c, a.ptr, &lda_c, b.ptr, &ldb_c, jpvt.ptr, &rcond, &rank, work.ptr, &lwork, &info);
    if (info != 0) return error.LapackFailed;

    var known_values: KnownPoints = .empty;
    errdefer known_values.deinit(allocator);

    for (var_names.keys(), 0..) |name, col| {
        const rx = @round(b[col]);
        const ry = @round(b[col + ldb]);
        if (rx >= 0 and ry >= 0) {
            try known_values.put(allocator, name, .{
                .x = @intFromFloat(rx),
                .y = @intFromFloat(ry),
            });
        }
    }

    return known_values;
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
