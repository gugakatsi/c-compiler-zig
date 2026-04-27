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

const CompilerDriverDs = @import("./compiler-driver-ds.zig");
const ReceivedCompilerCommand = CompilerDriverDs.ReceivedCompilerCommand;
const CompilerProdCmd = CompilerDriverDs.CompilerProdCmd;
const CompilerTestCmd = CompilerDriverDs.CompilerTestCmd;
const CompilerResults = CompilerDriverDs.CompilerResults;

const AssembledCompiler = @import("./compiler-driver-assambled.zig").AssembledCompiler;
const CFileHelper = @import("./file-sys-helper.zig").CFileHelper;

pub const CompilerTester = struct {
    allocator: std.mem.Allocator,
    results: std.ArrayList(CompilerResults),
    cmd: CompilerTestCmd,

    pub fn init(
        allocator: std.mem.Allocator,
        cmd: CompilerTestCmd,
    ) CompilerTester {
        return .{
            .allocator = allocator,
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
            self.allocator,
            dir_path,
        );

        defer {
            for (file_paths) |p| self.allocator.free(p);
            self.allocator.free(file_paths);
        }

        try CFileHelper.deleteDirIfExists("test-compiler-out");
        try CFileHelper.createDir("test-compiler-out");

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
        try CFileHelper.deleteDirIfExists("test-compiler-out");
        try CFileHelper.createDir("test-compiler-out");

        try self.execOne(file_path, "test-compiler-out/out.s");
    }

    fn execOne(
        self: *CompilerTester,
        input_path: []const u8,
        output_path: []const u8,
    ) !void {
        var compiler = AssembledCompiler.init(
            self.allocator,
            input_path,
            output_path,
        );
        defer compiler.deinit();

        const asm_code = try compiler.executeViaStr();
        try CFileHelper.saveDataInFile(asm_code, output_path);

        const result = compiler.results orelse {
            return error.AssembledCompilerNoResultsError;
        };

        try self.results.append(self.allocator, result);
    }
};

// TESTS
const testing = std.testing;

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

test "CompilerTester exec file writes output asm" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const input_path = try writeTempFile(
        &tmp,
        "main.c",
        "int main(void) { return 123; }",
    );
    defer testing.allocator.free(input_path);

    const cmd = CompilerTestCmd{
        .srcType = .FILE,
        .path = input_path,
    };

    var tester = CompilerTester.init(testing.allocator, cmd);
    defer tester.deinit();

    try tester.exec();

    try testing.expectEqual(@as(usize, 1), tester.results.items.len);

    const out = try std.fs.cwd().readFileAlloc(
        testing.allocator,
        "test-compiler-out/out.s",
        1024 * 1024,
    );
    defer testing.allocator.free(out);

    try testing.expect(std.mem.indexOf(u8, out, ".globl _main") != null);
    try testing.expect(std.mem.indexOf(u8, out, "movl $123, %eax") != null);
    try testing.expect(std.mem.indexOf(u8, out, "ret") != null);

    try std.fs.cwd().deleteTree("test-compiler-out");
}

test "CompilerTester exec folder compiles multiple files" {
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

    const cmd = CompilerTestCmd{
        .srcType = .FOLDER,
        .path = cases_path,
    };

    var tester = CompilerTester.init(testing.allocator, cmd);
    defer tester.deinit();

    try tester.exec();

    try testing.expectEqual(@as(usize, 2), tester.results.items.len);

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

test "CompilerTester exec file propagates malformed source error" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const input_path = try writeTempFile(
        &tmp,
        "bad.c",
        "int main(void) { return ; }",
    );
    defer testing.allocator.free(input_path);

    const cmd = CompilerTestCmd{
        .srcType = .FILE,
        .path = input_path,
    };

    var tester = CompilerTester.init(testing.allocator, cmd);
    defer tester.deinit();

    try testing.expectError(
        error.ParserMailFormedExpression,
        tester.exec(),
    );

    try std.fs.cwd().deleteTree("test-compiler-out");
}

test "CompilerTester exec folder with empty folder produces no results" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    try tmp.dir.makeDir("empty");

    const empty_path = try tmp.dir.realpathAlloc(testing.allocator, "empty");
    defer testing.allocator.free(empty_path);

    const cmd = CompilerTestCmd{
        .srcType = .FOLDER,
        .path = empty_path,
    };

    var tester = CompilerTester.init(testing.allocator, cmd);
    defer tester.deinit();

    try tester.exec();

    try testing.expectEqual(@as(usize, 0), tester.results.items.len);

    try std.fs.cwd().deleteTree("test-compiler-out");
}
