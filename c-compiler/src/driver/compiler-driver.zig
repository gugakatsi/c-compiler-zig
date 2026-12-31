const std = @import("std");

const CompilerCore = @import("compiler-core");

const Lexer = CompilerCore.lexer.Lexer;
const Parser = CompilerCore.parser.Parser;
const Tacky = CompilerCore.tacky.Tacky;
const AsmGeneration = CompilerCore.asmGeneration.AsmGeneration;
const CodeEmission = CompilerCore.codeEmission.CodeEmission;

const trees = CompilerCore.ast;
const Tree = trees.Tree;
const Tokens = CompilerCore.tokens.TOKENS;
const TackyProgram = CompilerCore.tacky.TackyProgram;
// const Program = CompilerCore.Program;

const AssembledCompiler = @import("./compiler-driver-assambled.zig").AssembledCompiler;
const CFileHelper = @import("utilities").fsHelper.CFileHelper;

const CompilerDriverDs = @import("./compiler-driver-ds.zig");
const ReceivedCompilerCommand = CompilerDriverDs.ReceivedCompilerCommand;
const CompilerProdCmd = CompilerDriverDs.CompilerProdCmd;
const CompilerTestCmd = CompilerDriverDs.CompilerTestCmd;
const CompilerResults = CompilerDriverDs.CompilerResults;

const CompilerProdRunner = @import("./compiler-driver-prod-runner.zig").CompilerProdRunner;
const CompilerTester = @import("./compiler-driver-test-runner.zig").CompilerTester;

pub const CompilerDriver = struct {
    allocator: std.mem.Allocator,
    io: std.Io,
    commandParser: *CompilerArgsParser,

    pub fn init(
        allocator: std.mem.Allocator,
        io: std.Io,
        parser: *CompilerArgsParser,
    ) CompilerDriver {
        return .{
            .io = io,
            .allocator = allocator,
            .commandParser = parser,
        };
    }

    pub fn deinit(self: *CompilerDriver) void {
        _ = self;
        // self.commandParser.deinit();
    }

    pub fn executeCommand(self: *CompilerDriver) !void {
        const cmd = try self.commandParser.parse();

        switch (cmd) {
            .prodCmd => |prod| try self.execProdCommand(prod),
            .testCmd => |test_cmd| try self.execTestCommand(test_cmd),
        }
    }

    fn execProdCommand(self: *CompilerDriver, cmd: CompilerProdCmd) !void {
        const compiler = AssembledCompiler.init(
            self.allocator,
            self.io,
            cmd.fileNames[0],
            cmd.out,
        );

        var runner = CompilerProdRunner.init(compiler, cmd);
        defer runner.deinit();

        try runner.exec();
    }

    fn execTestCommand(self: *CompilerDriver, cmd: CompilerTestCmd) !void {
        var tester = CompilerTester.init(self.allocator, self.io, cmd);
        defer tester.deinit();

        try tester.exec();
    }
};

const testing = std.testing;
const driver_mod = @import("./compiler-driver.zig");
const parser_mod = @import("./compiler-driver-parser.zig");
const CompilerArgsParser = parser_mod.CompilerArgsParser;

fn writeTempFile(
    tmp: *testing.TmpDir,
    name: []const u8,
    content: []const u8,
) ![]const u8 {
    try tmp.dir.writeFile(.{
        .sub_path = name,
        .data = content,
    });

    return try tmp.dir.realpathAlloc(testing.allocator, name);
}

test "CompilerDriver executes compiler command and writes output asm" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const input_path = try writeTempFile(
        &tmp,
        "main.c",
        "int main(void) { return 123; }",
    );
    defer testing.allocator.free(input_path);

    const output_path = try std.fs.path.join(testing.allocator, &.{
        std.fs.path.dirname(input_path).?,
        "out.s",
    });
    defer testing.allocator.free(output_path);

    const args = [_][]const u8{
        "compiler",
        input_path,
        output_path,
    };

    const parser = CompilerArgsParser.init(args[0..]);

    var driver = CompilerDriver.init(testing.allocator, parser);
    defer driver.deinit();

    try driver.executeCommand();

    const out = try std.fs.cwd().readFileAlloc(
        testing.allocator,
        output_path,
        1024 * 1024,
    );
    defer testing.allocator.free(out);

    try testing.expect(std.mem.indexOf(u8, out, ".globl _main") != null);
    try testing.expect(std.mem.indexOf(u8, out, "movl $123, %eax") != null);
    try testing.expect(std.mem.indexOf(u8, out, "ret") != null);
}

test "CompilerDriver propagates parser error for malformed compiler input" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const input_path = try writeTempFile(
        &tmp,
        "bad.c",
        "int main(void) { return ; }",
    );
    defer testing.allocator.free(input_path);

    const output_path = try std.fs.path.join(testing.allocator, &.{
        std.fs.path.dirname(input_path).?,
        "bad_out.s",
    });
    defer testing.allocator.free(output_path);

    const args = [_][]const u8{
        "compiler",
        input_path,
        output_path,
    };

    const parser = CompilerArgsParser.init(args[0..]);

    var driver = CompilerDriver.init(testing.allocator, parser);
    defer driver.deinit();

    try testing.expectError(
        error.ParserMailFormedExpression,
        driver.executeCommand(),
    );
}

test "CompilerDriver executes test file command" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const input_path = try writeTempFile(
        &tmp,
        "main.c",
        "int main(void) { return 7; }",
    );
    defer testing.allocator.free(input_path);

    const args = [_][]const u8{
        "test",
        "file",
        input_path,
    };

    const parser = CompilerArgsParser.init(args[0..]);

    var driver = CompilerDriver.init(testing.allocator, parser);
    defer driver.deinit();

    try driver.executeCommand();

    const out = try std.fs.cwd().readFileAlloc(
        testing.allocator,
        "test-compiler-out/out.s",
        1024 * 1024,
    );
    defer testing.allocator.free(out);

    try testing.expect(std.mem.indexOf(u8, out, ".globl _main") != null);
    try testing.expect(std.mem.indexOf(u8, out, "movl $7, %eax") != null);

    try std.fs.cwd().deleteTree("test-compiler-out");
}

test "CompilerDriver executes test folder command" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.makeDir("cases");

    try tmp.dir.writeFile(.{
        .sub_path = "cases/a.c",
        .data = "int main(void) { return 1; }",
    });

    try tmp.dir.writeFile(.{
        .sub_path = "cases/b.c",
        .data = "int main(void) { return 2; }",
    });

    const cases_path = try tmp.dir.realpathAlloc(testing.allocator, "cases");
    defer testing.allocator.free(cases_path);

    const args = [_][]const u8{
        "test",
        "folder",
        cases_path,
    };

    const parser = CompilerArgsParser.init(args[0..]);

    var driver = CompilerDriver.init(testing.allocator, parser);
    defer driver.deinit();

    try driver.executeCommand();

    const out0 = try std.fs.cwd().readFileAlloc(
        testing.allocator,
        "test-compiler-out/test-0.s",
        1024 * 1024,
    );
    defer testing.allocator.free(out0);

    const out1 = try std.fs.cwd().readFileAlloc(
        testing.allocator,
        "test-compiler-out/test-1.s",
        1024 * 1024,
    );
    defer testing.allocator.free(out1);

    try testing.expect(std.mem.indexOf(u8, out0, ".globl _main") != null);
    try testing.expect(std.mem.indexOf(u8, out1, ".globl _main") != null);

    try std.fs.cwd().deleteTree("test-compiler-out");
}

test "CompilerDriver returns invalid command error" {
    const args = [_][]const u8{"unknown"};

    const parser = CompilerArgsParser.init(args[0..]);

    var driver = CompilerDriver.init(testing.allocator, parser);
    defer driver.deinit();

    try testing.expectError(error.NoSuchCommand, driver.executeCommand());
}
