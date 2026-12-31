const std = @import("std");

const CompilerCore = @import("compiler-core");

const Lexer = CompilerCore.lexer.Lexer;
const Parser = CompilerCore.parser.Parser;
const Tacky = CompilerCore.tacky.Tacky;
const AsmGeneration = CompilerCore.asmGeneration.AsmGeneration;
const CodeEmission = CompilerCore.codeEmission.CodeEmission;
const SemanticAnalysis = CompilerCore.semAnalysis.SemanticAnalysis;
const temps = CompilerCore.tempRegistries;
const TempVarRegistry = temps.TempVarRegistry;

const trees = CompilerCore.ast;
const Tree = trees.Tree;
const Tokens = CompilerCore.tokens.TOKENS;
const TackyProgram = CompilerCore.tacky.TackyProgram;
// const Program = CompilerCore.Program;

const CompilerResults = @import("./compiler-driver-ds.zig").CompilerResults;

pub const AssembledCompiler = struct {
    allocator: std.mem.Allocator,
    io: std.Io,

    lexer: ?Lexer = null,
    parser: ?Parser = null,
    tacky: ?Tacky = null,
    asmGeneration: ?AsmGeneration = null,
    codeGen: ?CodeEmission = null,
    semAnalysis: ?SemanticAnalysis = null,

    globalTempVarRegistry: ?TempVarRegistry = null,

    inputFileName: []const u8,
    outputFileName: []const u8,

    results: ?CompilerResults = null,

    pub fn init(
        allocator: std.mem.Allocator,
        io: std.Io,
        inputFileName: []const u8,
        outputFileName: []const u8,
    ) AssembledCompiler {
        return .{
            .allocator = allocator,
            .io = io,
            .inputFileName = inputFileName,
            .outputFileName = outputFileName,
        };
    }

    pub fn deinit(self: *AssembledCompiler) void {
        if (self.codeGen) |*x| x.deinit();
        if (self.asmGeneration) |*x| x.deinit();
        if (self.tacky) |*x| x.deinit();
        if (self.parser) |*x| x.deinit();
        if (self.lexer) |*x| x.deinit();
        if (self.semAnalysis) |*x| {
            x.deinit() catch unreachable;
        }
    }

    pub fn executeViaStr(self: *AssembledCompiler) ![]const u8 {
        var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
        self.globalTempVarRegistry = .{};
        var tempVarRegistry = self.globalTempVarRegistry orelse return error.CompilerDriverErrorNoTempVarRegistry;

        self.lexer = try Lexer.init(self.allocator, self.io, self.inputFileName, self.outputFileName);
        try self.lexer.?.tokenize();

        if (self.lexer.?.tokens.items.len == 0) {
            return error.AssembledCompilerErrorZeroTokens;
        }

        std.debug.print("TOKENS ASSAMBLED:\n{any}\n", .{self.lexer.?.tokens.items});

        self.parser = Parser.init(self.allocator, self.lexer.?.tokens.items);
        try self.parser.?.parse();

        self.semAnalysis = SemanticAnalysis.init(&arena, self.parser.?.ast, &tempVarRegistry);
        try self.semAnalysis.?.resolve();
        try self.semAnalysis.?.resolveStatementLabels();
        try self.semAnalysis.?.typeCheck();

        self.tacky = Tacky.init(&arena, self.semAnalysis.?.transformedAst, &tempVarRegistry);
        try self.tacky.?.convertToTacky(&self.semAnalysis.?.symTable);

        const tacky_program = &(self.tacky.?.tackyProgramOutput orelse {
            return error.AssembledCompilerErrorNoTackyOutput;
        });

        // std.debug.print("CODE:\n{any}\n", .{tacky_program});

        self.asmGeneration = AsmGeneration.init(self.allocator, tacky_program, &self.semAnalysis.?.symTable);
        try self.asmGeneration.?.build();

        const asm_program = self.asmGeneration.?.programOutput orelse {
            return error.AssembledCompilerErrorNoAsmOutput;
        };

        self.codeGen = CodeEmission.init(self.allocator, asm_program);
        try self.codeGen.?.buildCode();

        // store results
        if (self.tacky.?.tackyProgramOutput) |*tackyProgram| {
            if (self.asmGeneration.?.programOutput) |*asmProgram| {
                self.results = .{
                    .tokens = self.lexer.?.tokens.items,
                    .ast = &self.parser.?.ast,
                    .tackyProgram = tackyProgram,
                    .asmProgram = asmProgram,
                    .code = self.codeGen.?.toStr(),
                };
            } else return error.AssembledCompilerErrorNoAsmOutput;
        } else return error.AssembledCompilerErrorNoTackyOutput;

        return self.codeGen.?.toStr();
    }
};

// TESTS
// const testing = std.testing;

// fn writeTempFile(
//     tmp: *testing.TmpDir,
//     name: []const u8,
//     content: []const u8,
// ) ![]const u8 {
//     try tmp.dir.writeFile(.{
//         .sub_path = name,
//         .data = content,
//     });

//     return try tmp.dir.realpathAlloc(testing.allocator, name);
// }

// test "AssembledCompiler compiles simple return constant to asm string" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     const input_path = try writeTempFile(
//         &tmp,
//         "main.c",
//         "int main(void) { return 123; }",
//     );
//     defer testing.allocator.free(input_path);

//     var compiler = AssembledCompiler.init(
//         testing.allocator,
//         input_path,
//         "out.s",
//     );
//     defer compiler.deinit();

//     const code = try compiler.executeViaStr();

//     try testing.expect(std.mem.indexOf(u8, code, ".globl _main") != null);
//     try testing.expect(std.mem.indexOf(u8, code, "_main:") != null);
//     try testing.expect(std.mem.indexOf(u8, code, "movl $123, %eax") != null);
//     try testing.expect(std.mem.indexOf(u8, code, "ret") != null);
// }

// test "AssembledCompiler stores results after successful compile" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     const input_path = try writeTempFile(
//         &tmp,
//         "main.c",
//         "int main(void) { return 7; }",
//     );
//     defer testing.allocator.free(input_path);

//     var compiler = AssembledCompiler.init(
//         testing.allocator,
//         input_path,
//         "out.s",
//     );
//     defer compiler.deinit();

//     _ = try compiler.executeViaStr();

//     const results = compiler.results orelse return error.ExpectedCompilerResults;

//     try testing.expect(results.tokens.len > 0);
//     try testing.expectEqualStrings("main", results.tackyProgram.function.identifier);
//     try testing.expectEqualStrings("main", results.asmProgram.function.name);
//     try testing.expect(std.mem.indexOf(u8, results.code, "movl $7, %eax") != null);
// }

// test "AssembledCompiler rejects empty file" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     const input_path = try writeTempFile(&tmp, "empty.c", "");
//     defer testing.allocator.free(input_path);

//     var compiler = AssembledCompiler.init(
//         testing.allocator,
//         input_path,
//         "out.s",
//     );
//     defer compiler.deinit();

//     try testing.expectError(
//         error.AssembledCompilerErrorZeroTokens,
//         compiler.executeViaStr(),
//     );
// }

// test "AssembledCompiler rejects malformed program" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     const input_path = try writeTempFile(
//         &tmp,
//         "bad.c",
//         "int main(void) { return ; }",
//     );
//     defer testing.allocator.free(input_path);

//     var compiler = AssembledCompiler.init(
//         testing.allocator,
//         input_path,
//         "out.s",
//     );
//     defer compiler.deinit();

//     try testing.expectError(
//         error.ParserMailFormedExpression,
//         compiler.executeViaStr(),
//     );
// }

// test "AssembledCompiler compiles unary negation" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     const input_path = try writeTempFile(
//         &tmp,
//         "neg.c",
//         "int main(void) { return -5; }",
//     );
//     defer testing.allocator.free(input_path);

//     var compiler = AssembledCompiler.init(
//         testing.allocator,
//         input_path,
//         "out.s",
//     );
//     defer compiler.deinit();

//     const code = try compiler.executeViaStr();

//     std.debug.print("\nCODE:\n{s}\n", .{code});

//     try testing.expect(std.mem.indexOf(u8, code, "negl") != null);
//     try testing.expect(std.mem.indexOf(u8, code, "movl $5") != null);
// }
