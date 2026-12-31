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
        const start = self.argsCursor;
        _ = try self.peekArgs();

        self.advanceArgs();

        const out = try self.peekArgs();

        self.advanceArgs();

        return .{
            .fileNames = self.args[start..][0..1],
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

// Unit tests
const testing = std.testing;

test "parse compiler command" {
    const args = [_][]const u8{ "compiler", "input.c", "out.s" };

    var parser = CompilerArgsParser.init(args[0..]);
    const cmd = try parser.parse();

    switch (cmd) {
        .prodCmd => |prod| {
            try testing.expectEqual(@as(usize, 1), prod.fileNames.len);
            try testing.expectEqualStrings("input.c", prod.fileNames[0]);
            try testing.expectEqualStrings("out.s", prod.out);
        },
        else => return error.ExpectedProdCommand,
    }

    try testing.expectEqual(@as(usize, 3), parser.argsCursor);
}

test "parse test file command" {
    const args = [_][]const u8{ "test", "file", "tests/simple.c" };

    var parser = CompilerArgsParser.init(args[0..]);
    const cmd = try parser.parse();

    switch (cmd) {
        .testCmd => |test_cmd| {
            try testing.expectEqual(.FILE, test_cmd.srcType);
            try testing.expectEqualStrings("tests/simple.c", test_cmd.path);
        },
        else => return error.ExpectedTestCommand,
    }

    try testing.expectEqual(@as(usize, 3), parser.argsCursor);
}

test "parse test folder command" {
    const args = [_][]const u8{ "test", "folder", "tests" };

    var parser = CompilerArgsParser.init(args[0..]);
    const cmd = try parser.parse();

    switch (cmd) {
        .testCmd => |test_cmd| {
            try testing.expectEqual(.FOLDER, test_cmd.srcType);
            try testing.expectEqualStrings("tests", test_cmd.path);
        },
        else => return error.ExpectedTestCommand,
    }

    try testing.expectEqual(@as(usize, 3), parser.argsCursor);
}

test "parse fails on unknown command" {
    const args = [_][]const u8{"wat"};

    var parser = CompilerArgsParser.init(args[0..]);

    try testing.expectError(error.NoSuchCommand, parser.parse());
}

test "parse fails on empty args" {
    const args = [_][]const u8{};

    var parser = CompilerArgsParser.init(args[0..]);

    try testing.expectError(error.NoMoreArgs, parser.parse());
}

test "parse compiler command fails when input file missing" {
    const args = [_][]const u8{"compiler"};

    var parser = CompilerArgsParser.init(args[0..]);

    try testing.expectError(error.NoMoreArgs, parser.parse());
}

test "parse compiler command fails when output file missing" {
    const args = [_][]const u8{ "compiler", "input.c" };

    var parser = CompilerArgsParser.init(args[0..]);

    try testing.expectError(error.NoMoreArgs, parser.parse());
}

test "parse test command fails when kind missing" {
    const args = [_][]const u8{"test"};

    var parser = CompilerArgsParser.init(args[0..]);

    try testing.expectError(error.NoMoreArgs, parser.parse());
}

test "parse test command fails on invalid kind" {
    const args = [_][]const u8{ "test", "banana", "tests/simple.c" };

    var parser = CompilerArgsParser.init(args[0..]);

    try testing.expectError(error.InvalidTestType, parser.parse());
}

test "parse test file command fails when path missing" {
    const args = [_][]const u8{ "test", "file" };

    var parser = CompilerArgsParser.init(args[0..]);

    try testing.expectError(error.NoMoreArgs, parser.parse());
}

test "parse test folder command fails when path missing" {
    const args = [_][]const u8{ "test", "folder" };

    var parser = CompilerArgsParser.init(args[0..]);

    try testing.expectError(error.NoMoreArgs, parser.parse());
}

test "peekArgs returns current arg without advancing" {
    const args = [_][]const u8{ "compiler", "input.c", "out.s" };

    var parser = CompilerArgsParser.init(args[0..]);

    try testing.expectEqualStrings("compiler", try parser.peekArgs());
    try testing.expectEqual(@as(usize, 0), parser.argsCursor);
}

test "advanceArgs advances cursor" {
    const args = [_][]const u8{ "compiler", "input.c" };

    var parser = CompilerArgsParser.init(args[0..]);

    parser.advanceArgs();

    try testing.expectEqual(@as(usize, 1), parser.argsCursor);
    try testing.expectEqualStrings("input.c", try parser.peekArgs());
}
