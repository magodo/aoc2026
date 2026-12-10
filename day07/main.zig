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

const z3 = struct {
    pub const Z3_config = *opaque {};
    pub const Z3_context = *opaque {};
    pub const Z3_symbol = *opaque {};
    pub const Z3_sort = *opaque {};
    pub const Z3_ast = *opaque {};
    pub const Z3_solver = *opaque {};
    pub const Z3_model = *opaque {};
    pub const Z3_L_TRUE: c_int = 1;

    pub extern "c" fn Z3_mk_config() Z3_config;
    pub extern "c" fn Z3_del_config(c: Z3_config) void;
    pub extern "c" fn Z3_mk_context(c: Z3_config) Z3_context;
    pub extern "c" fn Z3_del_context(c: Z3_context) void;
    pub extern "c" fn Z3_mk_solver(c: Z3_context) Z3_solver;
    pub extern "c" fn Z3_solver_inc_ref(c: Z3_context, s: Z3_solver) void;
    pub extern "c" fn Z3_solver_dec_ref(c: Z3_context, s: Z3_solver) void;
    pub extern "c" fn Z3_solver_assert(c: Z3_context, s: Z3_solver, a: Z3_ast) void;
    pub extern "c" fn Z3_solver_check(c: Z3_context, s: Z3_solver) c_int;
    pub extern "c" fn Z3_solver_get_model(c: Z3_context, s: Z3_solver) Z3_model;
    pub extern "c" fn Z3_model_inc_ref(c: Z3_context, m: Z3_model) void;
    pub extern "c" fn Z3_model_dec_ref(c: Z3_context, m: Z3_model) void;
    pub extern "c" fn Z3_model_eval(c: Z3_context, m: Z3_model, t: Z3_ast, model_completion: bool, v: *Z3_ast) bool;
    pub extern "c" fn Z3_mk_real_sort(c: Z3_context) Z3_sort;
    pub extern "c" fn Z3_mk_int_symbol(c: Z3_context, i: c_int) Z3_symbol;
    pub extern "c" fn Z3_mk_const(c: Z3_context, s: Z3_symbol, ty: Z3_sort) Z3_ast;
    pub extern "c" fn Z3_mk_int64(c: Z3_context, v: i64, ty: Z3_sort) Z3_ast;
    pub extern "c" fn Z3_mk_eq(c: Z3_context, l: Z3_ast, r: Z3_ast) Z3_ast;
    pub extern "c" fn Z3_mk_add(c: Z3_context, num_args: c_uint, args: [*]const Z3_ast) Z3_ast;
    pub extern "c" fn Z3_mk_mul(c: Z3_context, num_args: c_uint, args: [*]const Z3_ast) Z3_ast;
    pub extern "c" fn Z3_get_numeral_rational_int64(c: Z3_context, v: Z3_ast, num: *i64, den: *i64) bool;
};

pub fn main(init: std.process.Init) !void {
    const io = init.io;
    const allocator = init.gpa;

    const file = try std.Io.Dir.cwd().openFile(io, "input.txt", .{});
    defer file.close(io);

    var instructions = try getInstructions(allocator, io, file);
    defer instructions.deinit(allocator);

    var known_values = try solveWithZ3(allocator, instructions);
    defer known_values.deinit(allocator);

    std.debug.print("{any}\n", .{known_values.get("SHOVEL").?});
    std.debug.print("{any}\n", .{known_values.get("X").?});
}

const VarPair = struct { x: z3.Z3_ast, y: z3.Z3_ast };

fn getOrCreateVar(
    allocator: std.mem.Allocator,
    ctx: z3.Z3_context,
    real_sort: z3.Z3_sort,
    vars: *std.StringArrayHashMapUnmanaged(VarPair),
    name: []const u8,
) !VarPair {
    const gop = try vars.getOrPut(allocator, name);
    if (!gop.found_existing) {
        const id: c_int = @intCast(gop.index);
        gop.value_ptr.* = .{
            .x = z3.Z3_mk_const(ctx, z3.Z3_mk_int_symbol(ctx, id * 2), real_sort),
            .y = z3.Z3_mk_const(ctx, z3.Z3_mk_int_symbol(ctx, id * 2 + 1), real_sort),
        };
    }
    return gop.value_ptr.*;
}

fn solveWithZ3(allocator: std.mem.Allocator, instructions: Instructions) !KnownPoints {
    const cfg = z3.Z3_mk_config();
    defer z3.Z3_del_config(cfg);

    const ctx = z3.Z3_mk_context(cfg);
    defer z3.Z3_del_context(ctx);

    const solver = z3.Z3_mk_solver(ctx);
    z3.Z3_solver_inc_ref(ctx, solver);
    defer z3.Z3_solver_dec_ref(ctx, solver);

    const real_sort = z3.Z3_mk_real_sort(ctx);
    const two = z3.Z3_mk_int64(ctx, 2, real_sort);

    var vars: std.StringArrayHashMapUnmanaged(VarPair) = .empty;
    defer vars.deinit(allocator);

    for (instructions.inner.items) |inst| {
        switch (inst) {
            .exact => |v| {
                const a = try getOrCreateVar(allocator, ctx, real_sort, &vars, v.this);
                z3.Z3_solver_assert(ctx, solver, z3.Z3_mk_eq(ctx, a.x, z3.Z3_mk_int64(ctx, @intCast(v.point.x), real_sort)));
                z3.Z3_solver_assert(ctx, solver, z3.Z3_mk_eq(ctx, a.y, z3.Z3_mk_int64(ctx, @intCast(v.point.y), real_sort)));
            },
            .relative => |v| {
                const a = try getOrCreateVar(allocator, ctx, real_sort, &vars, v.this);
                const b = try getOrCreateVar(allocator, ctx, real_sort, &vars, v.key);
                const rx = [_]z3.Z3_ast{ b.x, z3.Z3_mk_int64(ctx, v.dx, real_sort) };
                const ry = [_]z3.Z3_ast{ b.y, z3.Z3_mk_int64(ctx, v.dy, real_sort) };
                z3.Z3_solver_assert(ctx, solver, z3.Z3_mk_eq(ctx, a.x, z3.Z3_mk_add(ctx, 2, &rx)));
                z3.Z3_solver_assert(ctx, solver, z3.Z3_mk_eq(ctx, a.y, z3.Z3_mk_add(ctx, 2, &ry)));
            },
            .between => |v| {
                const a = try getOrCreateVar(allocator, ctx, real_sort, &vars, v.this);
                const b = try getOrCreateVar(allocator, ctx, real_sort, &vars, v.key1);
                const c = try getOrCreateVar(allocator, ctx, real_sort, &vars, v.key2);
                const lx = [_]z3.Z3_ast{ two, a.x };
                const ly = [_]z3.Z3_ast{ two, a.y };
                const rx = [_]z3.Z3_ast{ b.x, c.x };
                const ry = [_]z3.Z3_ast{ b.y, c.y };
                z3.Z3_solver_assert(ctx, solver, z3.Z3_mk_eq(ctx, z3.Z3_mk_mul(ctx, 2, &lx), z3.Z3_mk_add(ctx, 2, &rx)));
                z3.Z3_solver_assert(ctx, solver, z3.Z3_mk_eq(ctx, z3.Z3_mk_mul(ctx, 2, &ly), z3.Z3_mk_add(ctx, 2, &ry)));
            },
        }
    }

    if (z3.Z3_solver_check(ctx, solver) != z3.Z3_L_TRUE) return error.Unsatisfiable;

    const model = z3.Z3_solver_get_model(ctx, solver);
    z3.Z3_model_inc_ref(ctx, model);
    defer z3.Z3_model_dec_ref(ctx, model);

    var known_values: KnownPoints = .empty;
    errdefer known_values.deinit(allocator);

    var it = vars.iterator();
    while (it.next()) |entry| {
        var vx: z3.Z3_ast = undefined;
        var vy: z3.Z3_ast = undefined;
        if (!z3.Z3_model_eval(ctx, model, entry.value_ptr.x, true, &vx)) continue;
        if (!z3.Z3_model_eval(ctx, model, entry.value_ptr.y, true, &vy)) continue;

        var nx: i64 = undefined;
        var dx: i64 = undefined;
        var ny: i64 = undefined;
        var dy: i64 = undefined;
        if (z3.Z3_get_numeral_rational_int64(ctx, vx, &nx, &dx) and
            z3.Z3_get_numeral_rational_int64(ctx, vy, &ny, &dy) and
            dx == 1 and dy == 1 and nx >= 0 and ny >= 0)
        {
            try known_values.put(allocator, entry.key_ptr.*, .{
                .x = @intCast(nx),
                .y = @intCast(ny),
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
