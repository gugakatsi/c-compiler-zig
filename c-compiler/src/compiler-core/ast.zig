const std = @import("std");

const tokens_mod = @import("./tokens.zig");

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;
const TokenHelper = tokens_mod.TokenHelper;

// Major
pub const Tree = struct {
    allocator: std.mem.Allocator,
    rootFun: Function = undefined,
    funs: std.ArrayList(Function) = .empty,
    id: i32 = 0,

    exprStorage: std.AutoHashMap(i32, Expr) = undefined,

    pub fn init(allocator: std.mem.Allocator) Tree {
        return .{
            .allocator = allocator,
            .funs = .empty,
            .exprStorage = .init(allocator),
            .id = 0,
        };
    }

    pub fn deinit(self: *Tree) void {
        self.exprStorage.deinit();
        self.funs.deinit(self.allocator);
    }

    pub fn prettyPrint(self: *Tree) void {
        std.debug.print("\n[TREE ID]: {any}, number of funcs {any}\n", .{ self.id, self.funs.items.len });

        self.rootFun.prettyPrint();
        // for (self.funs.items) |fun| {
        //     fun.prettyPrint();
        // }
    }

    pub fn appendFunction(self: *Tree, fun: Function) !void {
        try self.funs.append(self.allocator, fun);
    }

    pub fn appendExpr(self: *Tree, id: i32, expr: Expr) !void {
        try self.exprStorage.put(id, expr);
    }

    pub fn getExpr(self: *Tree, id: i32) ?Expr {
        return self.exprStorage.get(id);
    }

    // pub fn getLastExpr(self: *Tree) !*Expr {
    //     if (self.exprStorage.items.len == 0) {
    //         return error.AstErrorExprStorageZero;
    //     }
    //     return &self.exprStorage.items[self.exprStorage.items.len - 1];
    // }
};

// Statements
pub const Statement = union(enum) {
    Return: ReturnStatement,

    pub fn prettyPrint(self: *Statement) void {
        std.debug.print("[STATEMENT]", .{});
        self.Return.prettyPrint();
    }
};

pub const ReturnStatement = struct {
    returnValue: Expr,

    pub fn prettyPrint(self: *ReturnStatement) void {
        std.debug.print("[RETURN EXPR]", .{});
        self.returnValue.prettyPrint();
    }
};

// Expressions
pub const Expr = union(enum) {
    Int: i64,
    UnaryOp: UnaryOperand,
    BinaryOp: BinaryOperand,

    pub fn prettyPrint(self: *Expr) void {
        switch (self) {
            .Int => {
                std.debug.print("EXPR VALUE: {any}", .{self.Int});
            },
            .UnaryOp => {
                self.UnaryOp.prettyPrint();
            },
        }
    }
};

// Binary OPS
pub const BinaryOperand = struct {
    operator: BinaryOperator,
    left: i32,
    right: i32,

    pub fn prettyPrint(self: *BinaryOperand) void {
        _ = self;
    }
};

pub const BinaryOperator = enum { Add, Subtract, Multiply, Divide, Remainder, And, Or, Equal, NotEqual, LessThan, LessOrEqual, GreaterThan, GreaterOrEqual };

// Unary OPS
pub const UnaryOperand = struct {
    operator: UnaryOperator,
    expr: i32,

    pub fn prettyPrint(self: *UnaryOperand) void {
        _ = self;
    }
};

pub const UnaryOperator = enum {
    NOT, // !
    COMPLEMENT, // ~
    NEGATE, // -
    DECREMENT, // -- (later)

    pub fn toStr(self: *UnaryOperator) []const u8 {
        return switch (self) {
            .COMPLEMENT => "~",
            .NEGATE => "-",
            .DECREMENT => "--",
            .NOT => "!",
        };
    }

    pub fn prettyPrint(self: *UnaryOperator) void {
        std.debug.print("UNARY OP: {s}\n", .{self.toStr()});
    }
};

// Function
pub const Function = struct {
    name: []const u8,
    body: Statement,

    pub fn prettyPrint(self: *Function) void {
        std.debug.print("FUNCTION NAME: {s}", .{self.name});
        self.body.prettyPrint();
    }
};
