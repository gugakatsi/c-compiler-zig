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
const Token = CompilerCore.tokens.Token;
const TackyProgram = CompilerCore.tacky.TackyProgram;
const Program = CompilerCore.asmGeneration.AsmProgram;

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
