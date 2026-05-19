const std = @import("std");

const CompilerCoreMod = @import("compiler-core");
const CompilerDriverMod = @import("compiler-driver");

const CommandParser = CompilerDriverMod.compilerDriverParser.CompilerArgsParser;
const CompilerDriver = CompilerDriverMod.driver.CompilerDriver;

pub fn main() !void {
    std.debug.print("C COMPILER IN ZIG.\n", .{});

    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer {
        const status = gpa.deinit();
        if (status == .leak) {
            std.debug.print("Memory leak detected!\n", .{});
        }
    }

    const allocator = gpa.allocator();

    const args = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args);

    for (args, 0..) |arg, i| {
        std.debug.print("ARGS: {d}: {s}\n", .{ i, arg });
    }

    if (args.len < 2) {
        std.debug.print("Usage: compiler <input.c> <out.s> | test <file|folder> <path>\n", .{});
        return;
    }

    // Skip executable name.
    var commandParser = CommandParser.init(args[1..]);
    var compilerDriver = CompilerDriver.init(allocator, &commandParser);
    defer compilerDriver.deinit();

    try compilerDriver.executeCommand();
}
