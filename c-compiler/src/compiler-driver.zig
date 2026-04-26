const std = @import("std");

const Lexer = @import("./lexer.zig").Lexer;
const Parser = @import("./parser.zig").Parser;
const Tacky = @import("./tacky.zig").Tacky;
const AsmGeneration = @import("./asm-generation.zig").AsmGeneration;
const CodeEmission = @import("./code-emission.zig").CodeEmission;

const trees = @import("./ast.zig");
const Tree = trees.Tree;
const Tokens = @import("./tokens.zig").TOKENS;
const TackyProgram = @import("./tacky.zig").TackyProgram;
const Program = @import("./asm-generation.zig");

pub const CompilerDriver = struct {
    allocator: std.mem.Allocator,
    commandParser: CompilerArgsParser,

    pub fn init(
        allocator: std.mem.Allocator,
        parser: CompilerArgsParser,
    ) CompilerDriver {
        return .{
            .allocator = allocator,
            .commandParser = parser,
        };
    }

    pub fn deinit(self: *CompilerDriver) void {
        self.commandParser.deinit();
    }

    pub fn executeCommand(self: *CompilerDriver) !void {
        const cmd = try self.commandParser.parse();

        switch (cmd) {
            .prodCmd => |prod| try self.execProdCommand(prod),
            .testCmd => |test_cmd| try self.execTestCommand(test_cmd),
        }
    }

    fn execProdCommand(self: *CompilerDriver, cmd: CompilerProdCmd) !void {
        var compiler = AssembledCompiler.init(
            self.allocator,
            cmd.fileNames[0],
            cmd.out,
        );
        defer compiler.deinit();

        var runner = CompilerProdRunner.init(compiler, cmd);
        try runner.exec();

        // Do not call runner.deinit() if compiler already deferred above.
        // Better: let runner own compiler, then:
        // defer runner.deinit();
    }

    fn execTestCommand(self: *CompilerDriver, cmd: CompilerTestCmd) !void {
        var tester = CompilerTester.init(self.allocator, cmd);
        defer tester.deinit();

        try tester.exec();
    }
};
