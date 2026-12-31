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

const CompilerDriverDs = @import("./compiler-driver-ds.zig");
const ReceivedCompilerCommand = CompilerDriverDs.ReceivedCompilerCommand;
const CompilerProdCmd = CompilerDriverDs.CompilerProdCmd;
const CompilerTestCmd = CompilerDriverDs.CompilerTestCmd;
const CompilerResults = CompilerDriverDs.CompilerResults;

const AssembledCompiler = @import("./compiler-driver-assambled.zig").AssembledCompiler;
const CFileHelper = @import("utilities").fsHelper.CFileHelper;

pub const CompilerTester = struct {
    allocator: std.mem.Allocator,
    io: std.Io,
    results: std.ArrayList(CompilerResults),
    cmd: CompilerTestCmd,

    pub fn init(
        allocator: std.mem.Allocator,
        io: std.Io,
        cmd: CompilerTestCmd,
    ) CompilerTester {
        return .{
            .allocator = allocator,
            .io = io,
            .results = .empty,
            .cmd = cmd,
        };
    }

    pub fn deinit(self: *CompilerTester) void {
        self.results.deinit(self.allocator);
    }

    pub fn exec(self: *CompilerTester) !void {
        switch (self.cmd.srcType) {
            .FOLDER => try self.execFolder(self.cmd.path),
            .FILE => try self.execFile(self.cmd.path),
        }
    }

    fn execFolder(self: *CompilerTester, dir_path: []const u8) !void {
        const file_paths = try CFileHelper.getFileNamesFromDir(
            self.io,
            self.allocator,
            dir_path,
        );

        defer {
            for (file_paths) |p| self.allocator.free(p);
            self.allocator.free(file_paths);
        }

        try CFileHelper.deleteDirIfExists(self.io, "test-compiler-out");
        try CFileHelper.createDir(self.io, "test-compiler-out");

        for (file_paths, 0..) |path, i| {
            const out_path = try std.fmt.allocPrint(
                self.allocator,
                "test-compiler-out/test-{d}.s",
                .{i},
            );
            defer self.allocator.free(out_path);

            try self.execOne(path, out_path);
        }
    }

    fn execFile(self: *CompilerTester, file_path: []const u8) !void {
        try CFileHelper.deleteDirIfExists(self.io, "test-compiler-out");
        try CFileHelper.createDir(self.io, "test-compiler-out");

        try self.execOne(file_path, "test-compiler-out/out.s");
    }

    fn execOne(
        self: *CompilerTester,
        input_path: []const u8,
        output_path: []const u8,
    ) !void {
        var compiler = AssembledCompiler.init(
            self.allocator,
            self.io,
            input_path,
            output_path,
        );
        defer compiler.deinit();

        const asmCode = compiler.executeViaStr() catch |err| {
            const content = try std.fmt.allocPrint(self.allocator, "{s}-{s}", .{ input_path, @errorName(err) });
            defer self.allocator.free(content);
            try CFileHelper.saveDataInFile(self.io, content, output_path);
            return;
        };
        const content = try std.fmt.allocPrint(self.allocator, "##{s}\n{s}", .{ input_path, asmCode });
        defer self.allocator.free(content);
        try CFileHelper.saveDataInFile(self.io, content, output_path);

        const result = compiler.results orelse {
            return error.AssembledCompilerNoResultsError;
        };

        try self.results.append(self.allocator, result);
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

// test "CompilerTester exec file writes output asm" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     const input_path = try writeTempFile(
//         &tmp,
//         "main.c",
//         "int main(void) { return 123; }",
//     );
//     defer testing.allocator.free(input_path);

//     const cmd = CompilerTestCmd{
//         .srcType = .FILE,
//         .path = input_path,
//     };

//     var tester = CompilerTester.init(testing.allocator, cmd);
//     defer tester.deinit();

//     try tester.exec();

//     try testing.expectEqual(@as(usize, 1), tester.results.items.len);

//     const out = try std.fs.cwd().readFileAlloc(
//         testing.allocator,
//         "test-compiler-out/out.s",
//         1024 * 1024,
//     );
//     defer testing.allocator.free(out);

//     try testing.expect(std.mem.indexOf(u8, out, ".globl _main") != null);
//     try testing.expect(std.mem.indexOf(u8, out, "movl $123, %eax") != null);
//     try testing.expect(std.mem.indexOf(u8, out, "ret") != null);

//     try std.fs.cwd().deleteTree("test-compiler-out");
// }

// test "CompilerTester exec folder compiles multiple files" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     try tmp.dir.makeDir("cases");

//     try tmp.dir.writeFile(.{
//         .sub_path = "cases/a.c",
//         .data = "int main(void) { return 1; }",
//     });

//     try tmp.dir.writeFile(.{
//         .sub_path = "cases/b.c",
//         .data = "int main(void) { return 2; }",
//     });

//     const cases_path = try tmp.dir.realpathAlloc(testing.allocator, "cases");
//     defer testing.allocator.free(cases_path);

//     const cmd = CompilerTestCmd{
//         .srcType = .FOLDER,
//         .path = cases_path,
//     };

//     var tester = CompilerTester.init(testing.allocator, cmd);
//     defer tester.deinit();

//     try tester.exec();

//     try testing.expectEqual(@as(usize, 2), tester.results.items.len);

//     const out0 = try std.fs.cwd().readFileAlloc(
//         testing.allocator,
//         "test-compiler-out/test-0.s",
//         1024 * 1024,
//     );
//     defer testing.allocator.free(out0);

//     const out1 = try std.fs.cwd().readFileAlloc(
//         testing.allocator,
//         "test-compiler-out/test-1.s",
//         1024 * 1024,
//     );
//     defer testing.allocator.free(out1);

//     try testing.expect(std.mem.indexOf(u8, out0, ".globl _main") != null);
//     try testing.expect(std.mem.indexOf(u8, out1, ".globl _main") != null);

//     try std.fs.cwd().deleteTree("test-compiler-out");
// }

// test "CompilerTester exec file propagates malformed source error" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     const input_path = try writeTempFile(
//         &tmp,
//         "bad.c",
//         "int main(void) { return ; }",
//     );
//     defer testing.allocator.free(input_path);

//     const cmd = CompilerTestCmd{
//         .srcType = .FILE,
//         .path = input_path,
//     };

//     var tester = CompilerTester.init(testing.allocator, cmd);
//     defer tester.deinit();

//     try testing.expectError(
//         error.ParserMailFormedExpression,
//         tester.exec(),
//     );

//     try std.fs.cwd().deleteTree("test-compiler-out");
// }

// test "CompilerTester exec folder with empty folder produces no results" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     try tmp.dir.makeDir("empty");

//     const empty_path = try tmp.dir.realpathAlloc(testing.allocator, "empty");
//     defer testing.allocator.free(empty_path);

//     const cmd = CompilerTestCmd{
//         .srcType = .FOLDER,
//         .path = empty_path,
//     };

//     var tester = CompilerTester.init(testing.allocator, cmd);
//     defer tester.deinit();

//     try tester.exec();

//     try testing.expectEqual(@as(usize, 0), tester.results.items.len);

//     try std.fs.cwd().deleteTree("test-compiler-out");
// }
