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
const CompilerDriverDs = @import("./compiler-driver-ds.zig");
const ReceivedCompilerCommand = CompilerDriverDs.ReceivedCompilerCommand;
const CompilerProdCmd = CompilerDriverDs.CompilerProdCmd;
const CompilerTestCmd = CompilerDriverDs.CompilerTestCmd;
const CompilerResults = CompilerDriverDs.CompilerResults;

const AssambledCompiler = @import("./compiler-driver-assambled.zig").AssambledCompiler;
const CFileHelper = @import("utilities").fsHelper.CFileHelper;

pub const CompilerProdRunner = struct {
    compiler: AssembledCompiler,
    cmd: CompilerProdCmd,

    pub fn init(compiler: AssembledCompiler, cmd: CompilerProdCmd) CompilerProdRunner {
        return .{
            .compiler = compiler,
            .cmd = cmd,
        };
    }

    pub fn deinit(self: *CompilerProdRunner) void {
        self.compiler.deinit();
    }

    pub fn exec(self: *CompilerProdRunner) !void {
        const asm_code = try self.compiler.executeViaStr();
        try CFileHelper.saveDataInFile(self.compiler.io, asm_code, self.cmd.out);
    }
};

const testing = std.testing;

// const runner_mod = @import("./compiler-prod-runner.zig");
// const assembled_mod = @import("./compiler-driver-assambled.zig");
// const ds = @import("./compiler-driver-ds.zig");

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

test "CompilerProdRunner writes emitted assembly to output file" {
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

    const compiler = AssembledCompiler.init(
        testing.allocator,
        input_path,
        output_path,
    );

    const cmd = CompilerProdCmd{
        .fileNames = &[_][]const u8{input_path},
        .out = output_path,
    };

    var runner = CompilerProdRunner.init(compiler, cmd);
    defer runner.deinit();

    try runner.exec();

    const output = try std.fs.cwd().readFileAlloc(
        testing.allocator,
        output_path,
        1024 * 1024,
    );
    defer testing.allocator.free(output);

    try testing.expect(std.mem.indexOf(u8, output, ".globl _main") != null);
    try testing.expect(std.mem.indexOf(u8, output, "_main:") != null);
    try testing.expect(std.mem.indexOf(u8, output, "movl $123, %eax") != null);
    try testing.expect(std.mem.indexOf(u8, output, "ret") != null);
}

test "CompilerProdRunner returns parser error for malformed source" {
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

    const compiler = AssembledCompiler.init(
        testing.allocator,
        input_path,
        output_path,
    );

    const cmd = CompilerProdCmd{
        .fileNames = &[_][]const u8{input_path},
        .out = output_path,
    };

    var runner = CompilerProdRunner.init(compiler, cmd);
    defer runner.deinit();

    try testing.expectError(
        error.ParserMailFormedExpression,
        runner.exec(),
    );
}
