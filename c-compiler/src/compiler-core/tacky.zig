const std = @import("std");

const tokens_mod = @import("./tokens.zig");
const trees = @import("./ast.zig");

const Tree = trees.Tree;
const Function = trees.Function;
const Statement = trees.Statement;
const ReturnStatement = trees.ReturnStatement;
const Expr = trees.Expr;
const UnaryOperand = trees.UnaryOperand;
const UnaryOperator = trees.UnaryOperator;
const BinaryOperand = trees.BinaryOperand;
const BinaryOperator = trees.BinaryOperator;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

// program = Program(function_definition)
// function_definition = Function(identifier, 1 instruction* body)
// instruction = Return(val) | Unary(unary_operator, val src, val dst)
// val = Constant(int) | Var(identifier)
// unary_operator = Complement | Negate

pub const TackyProgram = struct {
    function: TackyFunction,
};

pub const TackyFunction = struct {
    identifier: []const u8,
    body: []TackyInstr,
};

pub const TackyInstr = union(enum) {
    Return: TackyReturn,
    Unary: TackyUnaryOp,
    BinaryOp: TackyBinaryOp,
};

pub const TackyNode = struct {};

pub const TackyVal = union(enum) {
    Constant: i64,
    Var: TackyTempVar,
};

pub const TackyTempVar = struct {
    name: []const u8,
};

pub const TackyBinaryOp = struct {
    operator: TackyBinaryOperator,
    src1: TackyVal,
    src2: TackyVal,
    dst: TackyVal,
};

pub const TackyUnaryOp = struct {
    operator: TackyUnaryOperator,
    src: TackyVal,
    dst: TackyVal,
};

pub const TackyReturn = struct {
    val: TackyVal,
};

pub const TackyUnaryOperator = enum {
    NEGATE,
    COMPLEMENT,
};

pub const TackyCopy = struct { src: TackyVal, dst: TackyVal };

pub const TackyJump = struct {
    target: []const u8,
};

pub const TackyJumpIfZero = struct {
    condition: TackyVal,
    target: []const u8,
};

pub const TackyJumpIfNotZero = struct {
    condition: TackyVal,
    target: []const u8,
};

pub const TackyLabel = struct {
    identifier: []const u8,
};

pub const TackyBinaryOperator = enum { SUBSTRACT, ADDITION, MULTIPLY, DIVIDE, REMAINDER };

pub const TempVarRegistry = struct {
    count: i64 = 0,

    pub fn getTempVarName(self: *TempVarRegistry, allocator: std.mem.Allocator) ![]const u8 {
        self.count += 1;
        return std.fmt.allocPrint(allocator, "tmp.{d}", .{self.count});
    }

    pub fn setCounter(self: *TempVarRegistry, c: i64) void {
        self.count = c;
    }

    pub fn resetCounter(self: *TempVarRegistry) void {
        self.count = 0;
    }
};

pub const Tacky = struct {
    allocator: std.mem.Allocator,

    globalTempVarRegistry: TempVarRegistry,
    instructions: std.ArrayList(TackyInstr),
    tackyProgramOutput: ?TackyProgram = null,

    ast: Tree,

    pub fn init(allocator: std.mem.Allocator, tree: Tree) Tacky {
        return Tacky{
            .allocator = allocator,
            .globalTempVarRegistry = TempVarRegistry{},
            .instructions = std.ArrayList(TackyInstr).empty,
            .ast = tree,
            .tackyProgramOutput = null, // not .tackyProgram
        };
    }

    fn freeVal(self: *Tacky, val: TackyVal) void {
        switch (val) {
            .Var => |v| self.allocator.free(v.name),
            else => {},
        }
    }

    pub fn deinit(self: *Tacky) void {
        if (self.tackyProgramOutput) |program| {
            for (program.function.body) |instr| {
                switch (instr) {
                    .Unary => |u| self.freeVal(u.dst),
                    .BinaryOp => |b| self.freeVal(b.dst),
                    else => {},
                }
            }

            self.allocator.free(program.function.body);
        } else {
            for (self.instructions.items) |instr| {
                switch (instr) {
                    .Unary => |u| self.freeVal(u.dst),
                    .BinaryOp => |b| self.freeVal(b.dst),
                    else => {},
                }
            }
        }

        self.instructions.deinit(self.allocator);
    }

    pub fn convertToTacky(self: *Tacky) !void {
        const rootFun = self.ast.rootFun;

        try self.getInstructions(rootFun.body);

        const instrs = try self.instructions.toOwnedSlice(self.allocator);

        self.tackyProgramOutput = .{
            .function = TackyFunction{
                .identifier = rootFun.name,
                .body = instrs,
            },
        };
    }

    pub fn getInstructions(self: *Tacky, stmt: Statement) !void {
        switch (stmt) {
            .Return => |ret_stmt| {
                const dst = try self.exprToTackyInstrs(ret_stmt.returnValue);
                try self.instructions.append(self.allocator, .{
                    .Return = .{ .val = dst },
                });
            },
        }
    }

    // FIXME: fully tranform to expr ids instead of Expr copyieng or pointers!
    // FIXME: .Var = TempId(123)
    //
    pub fn exprToTackyInstrs(self: *Tacky, expr: Expr) !TackyVal {
        switch (expr) {
            .Int => |int| {
                return TackyVal{
                    .Constant = int,
                };
            },
            .UnaryOp => {
                const unaryExpr = self.ast.getExpr(expr.UnaryOp.expr) orelse return error.TackyErrorNoExprWithIdDuringUnaryOp;
                const src = try self.exprToTackyInstrs(unaryExpr);
                const dstName = try self.globalTempVarRegistry.getTempVarName(self.allocator);
                const dst = TackyVal{ .Var = TackyTempVar{
                    .name = dstName,
                } };
                const tackyOp = try self.convertUnaryOperator(expr.UnaryOp.operator);
                try self.instructions.append(self.allocator, .{
                    .Unary = .{
                        .operator = tackyOp,
                        .src = src,
                        .dst = dst,
                    },
                });
                return dst;
            },
            .BinaryOp => {
                const leftExpr = self.ast.getExpr(expr.BinaryOp.left) orelse return error.TackyErrorNoExprWithIdDuringBinaryOp;
                const rightExpr = self.ast.getExpr(expr.BinaryOp.right) orelse return error.TackyErrorNoExprWithIdDuringBinaryOp;
                const src1 = try self.exprToTackyInstrs(leftExpr);
                const src2 = try self.exprToTackyInstrs(rightExpr);
                const dstName = try self.globalTempVarRegistry.getTempVarName(self.allocator);
                const dst = TackyVal{ .Var = TackyTempVar{
                    .name = dstName,
                } };
                const tackyOp = try self.convertBinaryOperator(expr.BinaryOp.operator);
                try self.instructions.append(self.allocator, .{
                    .BinaryOp = .{
                        .operator = tackyOp,
                        .src1 = src1,
                        .src2 = src2,
                        .dst = dst,
                    },
                });
                return dst;
            },
        }
    }

    pub fn convertBinaryOperator(self: *Tacky, operator: BinaryOperator) !TackyBinaryOperator {
        _ = self;
        switch (operator) {
            .Add => {
                return TackyBinaryOperator.ADDITION;
            },
            .Subtract => {
                return TackyBinaryOperator.SUBSTRACT;
            },
            .Divide => {
                return TackyBinaryOperator.DIVIDE;
            },
            .Multiply => {
                return TackyBinaryOperator.MULTIPLY;
            },
            .Remainder => {
                return TackyBinaryOperator.REMAINDER;
            },
        }
    }

    pub fn convertUnaryOperator(self: *Tacky, operator: UnaryOperator) !TackyUnaryOperator {
        _ = self;
        switch (operator) {
            .COMPLEMENT => {
                return TackyUnaryOperator.COMPLEMENT;
            },
            .NEGATE => {
                return TackyUnaryOperator.NEGATE;
            },
            .DECREMENT => {
                return error.TackyErrorNoDecrementOperatorSupported;
            },
        }
    }
};
