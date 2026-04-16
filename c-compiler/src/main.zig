const std = @import("std");

const mvzr = @import("./mvzr.zig");

pub fn main() !void {
    // Prints to stderr, ignoring potential errors.
    std.debug.print("All your {s} are belong to us.\n", .{mvzr.match("int something;", ".+").?.slice});
}
