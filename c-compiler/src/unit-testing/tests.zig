const std = @import("std");

test {
    _ = @import("./asm-gen-test.zig");
}

test "test test" {
    try std.testing.expect(1 == 1);
}
