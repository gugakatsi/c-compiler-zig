const std = @import("std");

const mvzr = @import("./mvzr.zig");

pub fn main() !void {
    // Prints to stderr, ignoring potential errors.
    std.debug.print("C COMPILER IN ZIG.\n", .{});

    const args = try std.process.argsAlloc(std.heap.page_allocator);
    defer std.process.argsFree(std.heap.page_allocator, args);
    for (args, 0..) |arg, i| {
        std.debug.print("ARGS: {}: {s}\n", .{ i, arg });
    }

    if (args.len < 2) {
        std.debug.print("Usage: --chapter [foldername] --stage [lex|parse|codegen] or --compile filename]\n", .{});
        return;
    }

    if (std.mem.eql(u8, args[1], "chapter")) {
        try testMode(args);
    } else if (std.mem.eql(u8, args[1], "compile")) {
        try compileMode(args);
    } else {
        std.debug.print("[ZIG COMPILER CLI ERROR] invalid args {any}", .{args});
        return error.CliInvalidCliArgs;
    }
}

pub fn testMode(args: [][:0]u8) !void {
    if (args.len != 3) {
        return error.CliInvalidNumberOfArgs;
    }

    // const testsFolderName = args[2];
    // var stage = "lex";

    // if (args.len == 5) {
    //     stage = args[4];
    // }
}

pub fn compileMode(args: [][:0]u8) !void {
    _ = args;
    std.debug.print("DEV MODE", .{});
}
