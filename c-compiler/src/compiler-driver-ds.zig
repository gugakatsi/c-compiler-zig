const std = @import("std");

const Lexer = @import("./lexer.zig").Lexer;
const Parser = @import("./parser.zig").Parser;
const Tacky = @import("./tacky.zig").Tacky;
const AsmGeneration = @import("./asm-generation.zig").AsmGeneration;
const CodeEmission = @import("./code-emission.zig").CodeEmission;

const trees = @import("./ast.zig");
const Tree = trees.Tree;
const Token = @import("./tokens.zig").Token;
const TackyProgram = @import("./tacky.zig").TackyProgram;
const Program = @import("./asm-generation.zig").AsmProgram;

pub const ReceivedCompilerCommand = union(enum) {
    prodCmd: CompilerProdCmd,
    testCmd: CompilerTestCmd,
};

pub const CompilerProdCmd = struct {
    fileNames: []const []const u8,
    out: []const u8,
};

pub const CompilerTestCmd = struct {
    srcType: TEST_SRC_TYPE,
    path: []const u8,
    outFileName: ?[]const u8 = null,
    outputExes: bool = false,
    exeOutputDir: ?[]const u8 = null,
};

pub const TEST_SRC_TYPE = enum { FOLDER, FILE };

pub const CompilerResults = struct {
    tokens: []const Token,
    ast: *const Tree,
    tackyProgram: *const TackyProgram,
    asmProgram: *Program,
    code: []const u8,
};
