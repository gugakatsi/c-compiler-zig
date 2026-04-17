const std = @import("std");

const tokens_mod = @import("./tokens.zig");
const trees = @import("./ast.zig");

const Tree = trees.Tree;
const Function = trees.Function;
const Statement = trees.Statement;
const ReturnStatement = trees.ReturnStatement;
const Expr = trees.Expr;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

pub const AsmProgram = struct {
    function: AsmFunction,
};

pub const AsmFunction = struct {
    name: []const u8,
    instructions: []AsmInstruction,
};

pub const AsmInstruction = union(enum) {
    Move: AsmMoveInstr,
    Ret: ReturnInstr,
};

pub const AsmMoveInstr = struct {
    from: Operand,
    to: Operand,

    pub fn toStr(self: *const AsmMoveInstr, buf: []u8) ![]u8 {
        return std.fmt.bufPrint(buf, "mov {s}, {s}", .{
            self.from.toStr(),
            self.to.toStr(),
        });
    }
};

pub const ReturnInstr = struct {
    pub fn toStr() []const u8 {
        return "ret";
    }
};

pub const Operand = union(enum) {
    Register: RegisterOperand,
    ImmOperand: ImmOperand,
};

pub const RegisterOperand = union(enum) {
    EAX: EaxRegister,
};

pub const ImmOperand = union(enum) {
    Int: i64,
};

pub const EaxRegister = struct {
    pub fn toStr() []const u8 {
        return "%eax";
    }
};

pub const AsmGeneration = struct {
    allocator: std.mem.Allocator,

    asmCode: std.ArrayList(AsmInstruction) = .empty,
    ast: Tree,

    pub fn init(allocator: std.mem.Allocator, ast: Tree) AsmGeneration {
        return .{ .allocator = allocator, .asmCode = std.ArrayList(AsmInstruction).empty, .ast = ast };
    }

    pub fn deinit(self: *AsmGeneration) void {
        self.asmCode.deinit();
        self.ast.deinit();
    }

    pub build(self: *AsmGeneration) void {

    }
};
