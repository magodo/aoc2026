const std = @import("std");

pub fn main(init: std.process.Init) !void {
    try part1(init);
    try part2(init);
}

fn part1(init: std.process.Init) !void {
    const io = init.io;
    const allocator = init.gpa;

    const file = try std.Io.Dir.cwd().openFile(io, "input.txt", .{});
    defer file.close(io);
    var buf: [64]u8 = undefined;
    var reader = file.reader(io, &buf);
    var graph: std.AutoHashMapUnmanaged(struct { u64, u64 }, void) = .empty;
    defer graph.deinit(allocator);
    while (try reader.interface.takeDelimiter('\n')) |line| {
        const parts = std.mem.cutScalar(u8, line, '-').?;
        const v1 = try std.fmt.parseInt(u64, parts.@"0", 10);
        var it = std.mem.splitScalar(u8, parts.@"1", ',');
        while (it.next()) |v| {
            const v2 = try std.fmt.parseInt(u64, v, 10);

            // edge: v1->v2
            try graph.put(allocator, .{ v1, v2 }, {});
        }
    }

    // The idea is to repeated trim the outer edges, until there is only the inner most grid left (12 edges)
    while (true) {
        //std.debug.print("{d}\n", .{graph.count()});
        if (graph.count() == 12) {
            break;
        }

        var vertex_counts: std.AutoHashMapUnmanaged(u64, u64) = .empty;
        defer vertex_counts.deinit(allocator);
        var git = graph.iterator();
        while (git.next()) |e| {
            const v1 = e.key_ptr.@"0";
            const v2 = e.key_ptr.@"1";
            const gop1 = try vertex_counts.getOrPut(allocator, v1);
            if (!gop1.found_existing) {
                gop1.value_ptr.* = 1;
            } else {
                gop1.value_ptr.* += 1;
            }
            const gop2 = try vertex_counts.getOrPut(allocator, v2);
            if (!gop2.found_existing) {
                gop2.value_ptr.* = 1;
            } else {
                gop2.value_ptr.* += 1;
            }
        }

        // Remove the vertex whose link count is less than 4
        var to_remove: std.ArrayList(struct { u64, u64 }) = .empty;
        defer to_remove.deinit(allocator);

        git = graph.iterator();
        while (git.next()) |e| {
            if (vertex_counts.get(e.key_ptr.@"0").? < 4 or vertex_counts.get(e.key_ptr.@"1").? < 4) {
                try to_remove.append(allocator, e.key_ptr.*);
            }
        }

        for (to_remove.items) |item| {
            _ = graph.remove(item);
        }
    }

    // Calculate the mid number
    var vertex_counts: std.AutoHashMapUnmanaged(u64, u64) = .empty;
    defer vertex_counts.deinit(allocator);
    var git = graph.iterator();
    while (git.next()) |e| {
        const v1 = e.key_ptr.@"0";
        const v2 = e.key_ptr.@"1";
        const gop1 = try vertex_counts.getOrPut(allocator, v1);
        if (!gop1.found_existing) {
            gop1.value_ptr.* = 1;
        } else {
            gop1.value_ptr.* += 1;
        }
        const gop2 = try vertex_counts.getOrPut(allocator, v2);
        if (!gop2.found_existing) {
            gop2.value_ptr.* = 1;
        } else {
            gop2.value_ptr.* += 1;
        }
    }
    var it = vertex_counts.iterator();
    while (it.next()) |e| {
        if (e.value_ptr.* == 4) {
            std.debug.print("{d}\n", .{e.key_ptr.*});
        }
    }
}

const Graph = std.AutoHashMapUnmanaged(u64, std.AutoHashMapUnmanaged(u64, void));
const Distance = std.AutoHashMapUnmanaged(u64, u64);

fn part2(init: std.process.Init) !void {
    const io = init.io;
    const allocator = init.gpa;

    const file = try std.Io.Dir.cwd().openFile(io, "input.txt", .{});
    defer file.close(io);
    var buf: [64]u8 = undefined;
    var reader = file.reader(io, &buf);
    var graph: Graph = .empty;
    defer {
        var it = graph.valueIterator();
        while (it.next()) |inner| {
            inner.deinit(allocator);
        }
        graph.deinit(allocator);
    }
    while (try reader.interface.takeDelimiter('\n')) |line| {
        const parts = std.mem.cutScalar(u8, line, '-').?;
        const v1 = try std.fmt.parseInt(u64, parts.@"0", 10);
        var it = std.mem.splitScalar(u8, parts.@"1", ',');
        while (it.next()) |v| {
            const v2 = try std.fmt.parseInt(u64, v, 10);

            // edge: v1->v2
            try (try graph.getOrPutValue(allocator, v1, .empty)).value_ptr.put(allocator, v2, {});
            try (try graph.getOrPutValue(allocator, v2, .empty)).value_ptr.put(allocator, v1, {});
        }
    }

    // Calculate the distance from ID 1, 2, 3 to 2026
    var dists: [3]usize = undefined;
    const tgt = 2026;
    for (1..4) |id| {
        var dist: Distance = .empty;
        defer dist.deinit(allocator);
        var wl: std.ArrayList(usize) = .empty;
        defer wl.deinit(allocator);
        try wl.append(allocator, id);

        var distance: u64 = 0;
        while (dist.get(tgt) == null) {
            distance += 1;
            var new_wl: std.ArrayList(usize) = .empty;
            defer new_wl.deinit(allocator);
            for (wl.items) |source_id| {
                const target_ids = graph.get(source_id) orelse continue;
                var it = target_ids.iterator();
                while (it.next()) |target| {
                    const target_id = target.key_ptr.*;
                    if (dist.get(target_id) != null) {
                        continue;
                    }
                    try dist.put(allocator, target_id, distance);
                    try new_wl.append(allocator, target_id);
                }
            }
            wl.clearAndFree(allocator);
            try wl.appendSlice(allocator, new_wl.items);
        }

        dists[id - 1] = dist.get(tgt).?;
    }

    const distance = struct {
        const point = struct { usize, usize };
        fn f(p1: point, p2: point) usize {
            return @max(p1.@"0", p2.@"0") - @min(p1.@"0", p2.@"0") + @max(p1.@"1", p2.@"1") - @min(p1.@"1", p2.@"1");
        }
    }.f;

    for (0..graph.count()) |x| {
        for (0..graph.count()) |y| {
            if (distance(.{ x, y }, .{ 47, 30 }) != 29) {
                continue;
            }
            if (distance(.{ x, y }, .{ 29, 59 }) != 18) {
                continue;
            }
            if (distance(.{ x, y }, .{ 56, 35 }) != 33) {
                continue;
            }
            std.debug.print("{d}, {d}\n", .{ x, y });
        }
    }
}
