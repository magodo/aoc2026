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

    // Find two adjacent corners (A and B) to form the grid.
    // Given the distance between the above corners is L, for any point dA to A and dB to B, its axis is:
    // x = (dA-dB+L) / 2
    // y = (dA+dB-L) / 2

    var it = graph.iterator();
    const id_a = while (it.next()) |e| {
        if (e.value_ptr.*.count() == 2) {
            break e.key_ptr.*;
        }
    } else return error.NotFound;

    var id_a_it = graph.get(id_a).?.iterator();
    var id_next = id_a_it.next().?.key_ptr.*;
    var visited: std.AutoHashMapUnmanaged(u64, void) = .empty;
    defer visited.deinit(allocator);
    try visited.put(allocator, id_a, {});
    while (graph.get(id_next).?.count() != 2) {
        try visited.put(allocator, id_next, {});
        var iit = graph.get(id_next).?.iterator();
        id_next = while (iit.next()) |inner| {
            const id = inner.key_ptr.*;
            if (visited.contains(id)) {
                continue;
            }
            if (graph.get(id).?.count() == 4) {
                continue;
            }
            break id;
        } else return error.NotFound;
    }

    const id_b = id_next;

    std.debug.print("A = {d}, B = {d}, L = {d}\n", .{ id_a, id_b, visited.count() });

    // Now calculate every points Hamilton distance to A and B.
    var to_a_dists = try calcDist(allocator, id_a, graph);
    defer to_a_dists.deinit(allocator);

    var to_b_dists = try calcDist(allocator, id_b, graph);
    defer to_b_dists.deinit(allocator);

    const l = visited.count();

    const axis1 = calcPointer(to_a_dists.get(1).?, to_b_dists.get(1).?, l);
    const axis2 = calcPointer(to_a_dists.get(2).?, to_b_dists.get(2).?, l);
    const axis3 = calcPointer(to_a_dists.get(3).?, to_b_dists.get(3).?, l);
    const axis2026 = calcPointer(to_a_dists.get(2026).?, to_b_dists.get(2026).?, l);

    std.debug.print("1 = {any}, 2 = {any}, 3 = {any} 2026 = {any}\n", .{ axis1, axis2, axis3, axis2026 });
}

fn calcDist(allocator: std.mem.Allocator, id: usize, graph: Graph) !std.AutoHashMapUnmanaged(u64, usize) {
    var dists: std.AutoHashMapUnmanaged(u64, usize) = .empty;
    var wl: std.ArrayList(u64) = .empty;
    defer wl.deinit(allocator);
    try wl.append(allocator, id);
    var dist: usize = 0;
    while (wl.items.len != 0) {
        var new_wl: std.ArrayList(u64) = .empty;
        defer new_wl.deinit(allocator);
        for (wl.items) |src| {
            try dists.put(allocator, src, dist);
            var sit = graph.get(src).?.iterator();
            while (sit.next()) |e| {
                const dst = e.key_ptr.*;
                if (dists.contains(dst)) continue;
                if (std.mem.findScalar(usize, new_wl.items, dst) != null) continue;
                try new_wl.append(allocator, dst);
            }
        }
        wl.clearAndFree(allocator);
        try wl.appendSlice(allocator, new_wl.items);
        dist += 1;
    }
    return dists;
}

const Pointer = struct { x: usize, y: usize };

fn calcPointer(da: usize, db: usize, l: usize) Pointer {
    return .{
        .x = (da + l - db) / 2,
        .y = (da + db - l) / 2,
    };
}
