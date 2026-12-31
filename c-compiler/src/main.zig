const std = @import("std");

const CompilerDriverMod = @import("compiler-driver");

const CommandParser =
    CompilerDriverMod.compilerDriverParser.CompilerArgsParser;

const CompilerDriver =
    CompilerDriverMod.driver.CompilerDriver;

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;

    const args = try init.minimal.args.toSlice(
        init.arena.allocator(),
    );

    if (args.len != 4) {
        std.debug.print(
            \\Usage:
            \\  c_compiler_zig compiler <input.c> <out.s>
            \\  c_compiler_zig test file <path>
            \\  c_compiler_zig test folder <path>
            \\
        , .{});

        std.process.exit(2);
    }

    var commandParser = CommandParser.init(args[1..]);

    var compilerDriver = CompilerDriver.init(
        allocator,
        init.io,
        &commandParser,
    );
    defer compilerDriver.deinit();

    try compilerDriver.executeCommand();
}
