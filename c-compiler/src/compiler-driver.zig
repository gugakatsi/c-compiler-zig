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

pub const ReceivedCompilerCommand = union(enum) {
    prodCmd: CompilerProdCmd,
    testCmd: CompilerTestCmd,
};

pub const CompilerProdCmd = struct {
    fileNames: [][]const u8,
    out: []const u8,
};

pub const CompilerTestCmd = struct {
    srcType: TEST_SRC_TYPE,
    path: []const u8,
    outFileName: ?[]const u8,
    outputExes: bool = false,
    exeOutputDir: ?[]const u8,
};

pub const TEST_SRC_TYPE = enum { FOLDER, FILE };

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

// run --compiler file(s) (currently only 1 file support)
// run --test (folder|file) (folder|file) file|folderPath (1 only currently)
pub const CompilerArgsParser = struct {
    args: []const []const u8,
    argsCursor: usize = 0,

    pub fn init(args: []const []const u8) CompilerArgsParser {
        return .{ .args = args };
    }

    pub fn parse(self: *CompilerArgsParser) !ReceivedCompilerCommand {
        const arg = try self.peekArgs();

        if (std.mem.eql(u8, arg, "compiler")) {
            self.advanceArgs();

            return .{ .prodCmd = try self.parseCompilerCmd() };
        } else if (std.mem.eql(u8, arg, "test")) {
            self.advanceArgs();

            return .{ .testCmd = try self.parseTestCompilerCmd() };
        }

        return error.NoSuchCommand;
    }

    pub fn parseCompilerCmd(self: *CompilerArgsParser) !CompilerProdCmd {
        const file = try self.peekArgs();

        self.advanceArgs();

        const out = try self.peekArgs();

        self.advanceArgs();

        return .{
            .fileNames = &[_][]const u8{file},
            .out = out,
        };
    }

    pub fn parseTestCompilerCmd(self: *CompilerArgsParser) !CompilerTestCmd {
        const kind = try self.peekArgs();

        self.advanceArgs();

        if (std.mem.eql(u8, kind, "file")) {
            return try self.parseTestFileVariant();
        } else if (std.mem.eql(u8, kind, "folder")) {
            return try self.parseTestFolderVariant();
        }

        return error.InvalidTestType;
    }

    pub fn parseTestFolderVariant(self: *CompilerArgsParser) !CompilerTestCmd {
        const dir = try self.peekArgs();

        self.advanceArgs();

        return .{
            .srcType = .FOLDER,
            .path = dir,
        };
    }

    pub fn parseTestFileVariant(self: *CompilerArgsParser) !CompilerTestCmd {
        const filePath = try self.peekArgs();

        self.advanceArgs();

        return .{
            .srcType = .FILE,
            .path = filePath,
        };
    }

    pub fn peekArgs(self: *CompilerArgsParser) ![]const u8 {
        if (self.argsCursor >= self.args.len)
            return error.NoMoreArgs;

        return self.args[self.argsCursor];
    }

    pub fn advanceArgs(self: *CompilerArgsParser) void {
        self.argsCursor += 1;
    }
};

pub const CompilerResults = struct {
    tokens: []const Tokens,
    ast: *const Tree,
    tackyProgram: *const TackyProgram,
    asmProgram: *const Program,
    code: []const u8,
};

pub const AssembledCompiler = struct {
    allocator: std.mem.Allocator,

    lexer: ?Lexer = null,
    parser: ?Parser = null,
    tacky: ?Tacky = null,
    asmGeneration: ?AsmGeneration = null,
    codeGen: ?CodeEmission = null,

    inputFileName: []const u8,
    outputFileName: []const u8,

    results: ?CompilerResults = null,

    pub fn init(
        allocator: std.mem.Allocator,
        inputFileName: []const u8,
        outputFileName: []const u8,
    ) AssembledCompiler {
        return .{
            .allocator = allocator,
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
    }

    pub fn executeViaStr(self: *AssembledCompiler) ![]const u8 {
        self.lexer = try Lexer.init(self.allocator, self.inputFileName, self.outputFileName);
        try self.lexer.?.tokenize();

        if (self.lexer.?.tokens.items.len == 0) {
            return error.AssembledCompilerErrorZeroTokens;
        }

        self.parser = Parser.init(self.allocator, self.lexer.?.tokens.items);
        try self.parser.?.parse();

        self.tacky = Tacky.init(self.allocator, self.parser.?.ast);
        try self.tacky.?.convertToTacky();

        const tacky_program = &(self.tacky.?.tackyProgramOutput orelse {
            return error.AssembledCompilerErrorNoTackyOutput;
        });

        self.asmGeneration = AsmGeneration.init(self.allocator, tacky_program);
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
        try CFileHelper.saveDataInFile(asm_code, self.cmd.out);
    }
};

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

pub const CFileHelper = struct {
    pub fn getFileNamesFromDir(
        allocator: std.mem.Allocator,
        path: []const u8,
    ) ![][]const u8 {
        var list = std.ArrayList([]const u8).init(allocator);
        defer list.deinit();

        var dir = try std.fs.cwd().openDir(path, .{ .iterate = true });
        defer dir.close();

        var it = dir.iterate();

        while (try it.next()) |entry| {
            if (entry.kind != .file) continue;

            const full = try std.fmt.allocPrint(allocator, "{s}/{s}", .{
                path,
                entry.name,
            });

            try list.append(full); // keep it, DO NOT free here
        }

        return try list.toOwnedSlice();
    }

    pub fn createDir(path: []const u8) !void {
        std.fs.cwd().makeDir(path) catch |err| switch (err) {
            error.PathAlreadyExists => {},
            else => return err,
        };
    }

    pub fn deleteDirIfExists(path: []const u8) !void {
        try std.fs.cwd().deleteTree(path);
    }

    pub fn deleteDir(path: []const u8) !void {
        try std.fs.cwd().deleteTree(path);
    }

    pub fn clearDir(path: []const u8) !void {
        try deleteDir(path);
        try createDir(path);
    }

    pub fn saveDataInFile(data: []u8, path: []const u8) !void {
        var flag1 = true;
        std.fs.cwd().access(path, .{}) catch |err| {
            flag1 = if (err == error.FileNotFound) false else true;
        };

        if (flag1 == false) {
            const file = try std.fs.cwd().createFile(path, .{ .read = true });
            defer file.close();
            try file.writeAll(data);
        } else {
            const file = try std.fs.cwd().openFile(path, .{ .mode = .write_only });
            defer file.close();
            try file.writeAll(data);
        }
    }

    pub fn writeFileIntoDir(
        dir_path: []const u8,
        file_name: []const u8,
        content: []const u8,
    ) !void {
        try createDir(dir_path);

        var dir = try std.fs.cwd().openDir(dir_path, .{});

        defer dir.close();

        try dir.writeFile(.{
            .sub_path = file_name,
            .data = content,
        });
    }

    pub fn readFile(
        allocator: std.mem.Allocator,
        path: []const u8,
    ) ![]u8 {
        return try std.fs.cwd().readFileAlloc(allocator, path, std.math.maxInt(usize));
    }
};
