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
    commandParser: CompilerArgsParser,
    prodRunner: CompilerProdRunner,
    testRunner: CompilerTester,

    pub fn init(parser: CompilerArgsParser, prod: CompilerProdRunner, tester: CompilerTester) CompilerDriver {
        return .{ .commandParser = parser, .prodRunner = prod, .testRunner = tester };
    }

    pub fn deinit(self: *CompilerDriver) void {
        self.commandParser.deinit();
        self.prodRunner.deinit();
        self.testRunner.deinit();
    }

    pub fn processArgs(self: *CompilerDriver) void {}

    pub fn parseArgs(self: *CompilerDriver) void {}

    pub fn execTestCommand(self: *CompilerDriver) void {}

    pub fn execProdCommand(self: *CompilerDriver) void {}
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
    pub fn init(self: *CompilerProdRunner) CompilerProdRunner {}

    pub fn deinit(self: *CompilerProdRunner) void {}

    pub fn exec(self: *CompilerProdRunner, command: CompilerProdCmd) !void {}
};

pub const CompilerTester = struct {
    pub fn init(self: *CompilerTester) CompilerProdRunner {}

    pub fn deinit(self: *CompilerTester) void {}

    pub fn exec(self: *CompilerProdRunner, command: CompilerTestCmd) !void {}
};

pub const CFileHelper = struct {
    pub fn getFileNamesFromDir(path: []const u8) ![][]const u8 {}

    pub fn createDir() void {}

    pub fn deleteDir() void {}

    pub fn clearDir() void {}

    pub fn writeFileIntoDir(dir: []const u8, fileName: []const u8, content: []const u8) !void {}

    pub fn readFile(path: []const u8) !void {}
};
