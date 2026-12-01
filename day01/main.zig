const std = @import("std");

pub fn main(init: std.process.Init) !void {
    const file = try std.Io.Dir.cwd().openFile(init.io, "input.txt", .{});
    defer file.close(init.io);

    var buf: [4096]u8 = undefined;
    var file_reader = file.reader(init.io, &buf);
    const reader = &file_reader.interface;

    const gpa = init.gpa;

    var map: std.AutoHashMap(u32, usize) = .init(gpa);
    defer map.deinit();

    while (try reader.takeDelimiter('\n')) |line| {
        const num = try std.fmt.parseUnsigned(u32, line, 10);
        const entry = try map.getOrPutValue(num, 0);
        entry.value_ptr.* += 1;
    }

    const KV = std.AutoHashMap(u32, usize).KV;
    const kvs = try gpa.alloc(KV, map.count());
    defer gpa.free(kvs);

    var it = map.iterator();
    var i: usize = 0;
    while (it.next()) |e| : (i += 1) {
        kvs[i] = .{ .key = e.key_ptr.*, .value = e.value_ptr.* };
    }
    std.mem.sort(KV, kvs, {}, struct {
        fn lessThan(_: void, a: KV, b: KV) bool {
            return a.value > b.value;
        }
    }.lessThan);

    std.debug.print("{any}\n", .{kvs[0].key * kvs[1].key * kvs[2].key});
    const len = kvs.len;
    std.debug.print("{any}\n", .{kvs[len - 1].key * kvs[len - 2].key * kvs[len - 3].key});
}
