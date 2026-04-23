const std = @import("std");

pub const ReceivedCompilerCommand = union(enum) {
    prodCmd: CompilerProdCmd,
    testCmd: CompilerTestCmd,
};

pub const CompilerProdCmd = struct {
    fileNames: [][]const u8,
    exeName: []const u8,
};

pub const CompilerTestCmd = struct {
    srcType: TEST_SRC_TYPE,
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

pub const CompilerArgsParser = struct {
    args: [][:0]u8,
    argsCursor: usize = 0,

    pub fn init(
        args: [][:0]u8,
    ) CompilerArgsParser {
        return .{ .args = args, .argsCursor = 0 };
    }

    pub fn deinit(self: *CompilerArgsParser) void {
        _ = self;
    }

    pub fn parse(self: *CompilerArgsParser) !ReceivedCompilerCommand {}

    pub fn parseCompilerCmd(self: *CompilerArgsParser) !CompilerProdCmd {}

    pub fn parseTestCompilerCmd(self: *CompilerArgsParser) !CompilerTestCmd {}

    pub fn parseTestFolderVariant(self: *CompilerArgsParser) !CompilerTestCmd {}

    pub fn parseTestFileVariant(self: *CompilerArgsParser) !CompilerTestCmd {}

    pub fn peekArgs(self: *CompilerArgsParser) []const u8 {}

    pub fn advanceArgs(self: *CompilerArgsParser) !void {}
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
