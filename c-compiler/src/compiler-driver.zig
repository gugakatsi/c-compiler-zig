const std = @import("std");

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
