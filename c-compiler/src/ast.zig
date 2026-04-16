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

    pub fn init(allocator: std.mem.Allocator) Tree {
        return .{
            .allocator = allocator,
            .funs = .empty,
            .id = 0,
        };
    }

    pub fn deinit(self: *Tree) void {
        self.funs.deinit(self.allocator);
    }

    pub fn prettyPrint(self: *Tree) void {
        std.debug.print("\n[TREE ID]: {any}, number of funcs {any}\n", .{ self.id, self.funs.items.len });

        self.rootFun.prettyPrint();

        for (self.funs.items) |fun| {
            fun.prettyPrint();
        }
    }

    pub fn appendFunction(self: *Tree, fun: Function) !void {
        try self.funs.append(self.allocator, fun);
    }
};

// Statements
pub const Statement = union(enum) {
    Return: ReturnStatement,

    pub fn prettyPrint(self: *Statement) void {
        std.debug.print("[STATEMENT]");
        self.Return.prettyPrint();
    }
};

pub const ReturnStatement = struct {
    returnValue: Expr,

    pub fn prettyPrint(self: *ReturnStatement) void {
        std.debug.print("[RETURN EXPR]");
        self.returnValue.prettyPrint();
    }
};

// Expressions
pub const Expr = union(enum) {
    Int: i64,

    pub fn prettyPrint(self: *Expr) void {
        std.debug.print("EXPR VALUE: {any}", .{self.Int});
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
