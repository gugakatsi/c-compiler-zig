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
