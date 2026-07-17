const std = @import("std");

const tokens_mod = @import("./tokens.zig");

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;
const TokenHelper = tokens_mod.TokenHelper;

// Major
pub const Tree = struct {
    allocator: std.mem.Allocator,
    rootFun: Function = undefined,
    declarations: std.ArrayList(Declaration) = .empty,
    id: i32 = 0,

    exprStorage: std.AutoHashMap(i32, Expr) = undefined,
    stmntStorage: std.AutoHashMap(i32, Statement) = undefined,
    blockStorage: std.AutoHashMap(i32, Block) = undefined,

    pub fn init(allocator: std.mem.Allocator) Tree {
        return .{
            .allocator = allocator,
            .funs = .empty,
            .exprStorage = .init(allocator),
            .stmntStorage = .init(allocator),
            .blockStorage = .init(allocator),
            .id = 0,
        };
    }

    pub fn deinit(self: *Tree) void {
        for (self.funs.items) |function| {
            self.allocator.free(function.params);
            if (function.body) |body| {
                self.allocator.free(body.items);
            }
        }

        self.exprStorage.deinit();
        self.stmntStorage.deinit();

        // if (self.rootFun.body.len > 0) {
        //     self.allocator.free(self.rootFun.body);
        // }
        var it = self.blockStorage.iterator();
        while (it.next()) |entry| {
            self.allocator.free(entry.value_ptr.items);
        }
        self.blockStorage.deinit();

        self.funs.deinit(self.allocator);
    }

    pub fn prettyPrint(self: *Tree) void {
        std.debug.print("\n[TREE ID]: {any}, number of funcs {any}\n", .{ self.id, self.funs.items.len });

        self.rootFun.prettyPrint();
        // for (self.funs.items) |fun| {
        //     fun.prettyPrint();
        // }
    }

    pub fn appendDeclaration(self: *Tree, decl: Declaration) !void {
        try self.declarations.append(self.allocator, decl);
    }

    pub fn appendBlock(self: *Tree, id: i32, block: Block) !void {
        try self.blockStorage.put(id, block);
    }

    pub fn getBlock(self: *Tree, id: i32) ?Block {
        return self.blockStorage.get(id);
    }

    pub fn appendStmnt(self: *Tree, id: i32, stmnt: Statement) !void {
        try self.stmntStorage.put(id, stmnt);
    }

    pub fn getStmnt(self: *Tree, id: i32) ?Statement {
        return self.stmntStorage.get(id);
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
    If: IfStatement,
    Compound: Compound,
    Expression: Expr,
    Null,
    Break: Break,
    Continue: Continue,
    While: While,
    DoWhile: DoWhile,
    For: For,

    pub fn prettyPrint(self: *Statement) void {
        switch (self.*) {
            .Return => |*ret| ret.prettyPrint(),
            .Expression => |*expr| expr.prettyPrint(),
            .Null => std.debug.print("[NULL STATEMENT]\n", .{}),
        }
    }
};

pub const StatementId = i32;
pub const IfStatement = struct {
    cond: ExprId,
    thenStatement: StatementId,
    elseStatement: ?StatementId = null,
};

pub const ReturnStatement = struct {
    returnValue: Expr,

    pub fn prettyPrint(self: *ReturnStatement) void {
        std.debug.print("[RETURN EXPR]", .{});
        self.returnValue.prettyPrint();
    }
};

pub const Compound = struct {
    block: BlockId,
};

pub const BlockId = i32;
pub const Block = struct {
    items: []BlockItem,
};

// LOOPS
pub const Break = struct {
    labelIdentifier: []const u8,
};

pub const Continue = struct {
    labelIdentifier: []const u8,
};

pub const While = struct {
    labelIdentifier: []const u8,
    condition: ExprId,
    body: StatementId,
};

pub const DoWhile = struct {
    labelIdentifier: []const u8,
    condition: ExprId,
    body: StatementId,
};

pub const For = struct { labelIdentifier: []const u8, init: ForInit, condition: ?ExprId = null, exp: ?ExprId = null, body: StatementId };

pub const InitDecl = struct { decl: VariableDeclaration };

pub const InitExpr = struct {
    expr: ?ExprId = null,
};

pub const ForInit = union(enum) { InitExpr: InitExpr, Declaration: InitDecl };

// Expressions
pub const ExprId = i32; // ??

pub const FunctionCall = struct {
    identifier: []const u8,
    args: ?[]ExprId = null,
};

pub const FunctionDeclaration = struct {
    identifier: []const u8,
    params: []FunctionParam,
    body: ?Block = null,
    storageClass: ?StorageClass = null,
};

pub const VariableType = union(enum) { Int, Void };

pub const FunctionParam = struct {
    variableType: VariableType,
    identifier: []const u8,
};

pub const VariableDeclaration = struct {
    identifier: []const u8,
    init: ?ExprId = null,
    storageClass: ?StorageClass = null,
};

pub const Expr = union(enum) {
    Int: i64,
    UnaryOp: UnaryOperand,
    BinaryOp: BinaryOperand,
    Var: Var,
    Assignment: Assignment,
    Conditional: Conditional,
    FunctionCall: FunctionCall,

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

// <exp> ? <exp> : <exp>
pub const Conditional = struct { condition: ExprId, leftExpr: ExprId, rightExpr: ExprId };

// Block item
pub const BlockItem = union(enum) {
    statement: Statement,
    declaration: Declaration,
};

// Variable
pub const Var = struct {
    identifier: []const u8,
};

pub const Assignment = struct {
    leftExpr: ExprId,
    rightExpr: ExprId,
};

pub const StorageClass = enum { STATIC, EXTERN };

pub const Declaration = union(enum) { VarDecl: VariableDeclaration, FuncDecl: FunctionDeclaration };

// Binary OPS
pub const BinaryOperand = struct {
    operator: BinaryOperator,
    left: ExprId,
    right: ExprId,

    pub fn prettyPrint(self: *BinaryOperand) void {
        _ = self;
    }
};

pub const BinaryOperator = enum { Add, Subtract, Multiply, Divide, Remainder, And, Or, Equal, NotEqual, LessThan, LessOrEqual, GreaterThan, GreaterOrEqual };

// Unary OPS
pub const UnaryOperand = struct {
    operator: UnaryOperator,
    expr: ExprId,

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
    body: Block,

    pub fn prettyPrint(self: *Function) void {
        std.debug.print("FUNCTION NAME: {s}", .{self.name});
        self.body.prettyPrint();
    }
};
