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

    exprStorage: std.ArrayList(Expr) = .empty,

    pub fn init(allocator: std.mem.Allocator) Tree {
        return .{
            .allocator = allocator,
            .funs = .empty,
            .exprStorage = .empty,
            .id = 0,
        };
    }

    pub fn deinit(self: *Tree) void {
        self.exprStorage.deinit(self.allocator);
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

    pub fn appendExpr(self: *Tree, expr: Expr) !void {
        try self.exprStorage.append(self.allocator, expr);
    }

    pub fn getLastExpr(self: *Tree) !*Expr {
        if (self.exprStorage.items.len == 0) {
            return error.AstErrorExprStorageZero;
        }
        return &self.exprStorage.items[self.exprStorage.items.len - 1];
    }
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

// Unary OPS
pub const UnaryOperand = struct {
    operator: UnaryOperator,
    expr: *Expr,

    pub fn prettyPrint(self: *UnaryOperand) void {
        _ = self;
    }
};

pub const UnaryOperator = enum {
    COMPLEMENT, // ~
    NEGATE, // -
    DECREMENT, // -- (later)

    pub fn toStr(self: *UnaryOperator) []const u8 {
        return switch (self) {
            .COMPLEMENT => "~",
            .NEGATE => "-",
            .DECREMENT => "--",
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

// TESTS
// const testing = std.testing;

// fn makeReturnFunction(name: []const u8, value: i64) Function {
//     return .{
//         .name = name,
//         .body = Statement{
//             .Return = ReturnStatement{
//                 .returnValue = Expr{ .Int = value },
//             },
//         },
//     };
// }

// test "Tree.init initializes empty tree" {
//     var tree = Tree.init(testing.allocator);
//     defer tree.deinit();

//     try testing.expectEqual(@as(i32, 0), tree.id);
//     try testing.expectEqual(@as(usize, 0), tree.funs.items.len);
// }

// test "appendFunction adds one function" {
//     var tree = Tree.init(testing.allocator);
//     defer tree.deinit();

//     const fun = makeReturnFunction("main", 2);
//     try tree.appendFunction(fun);

//     try testing.expectEqual(@as(usize, 1), tree.funs.items.len);
//     try testing.expectEqualStrings("main", tree.funs.items[0].name);

//     switch (tree.funs.items[0].body) {
//         .Return => |ret_stmt| {
//             switch (ret_stmt.returnValue) {
//                 .Int => |value| try testing.expectEqual(@as(i64, 2), value),
//             }
//         },
//     }
// }

// test "appendFunction adds multiple functions in order" {
//     var tree = Tree.init(testing.allocator);
//     defer tree.deinit();

//     try tree.appendFunction(makeReturnFunction("main", 1));
//     try tree.appendFunction(makeReturnFunction("foo", 22));
//     try tree.appendFunction(makeReturnFunction("bar", 333));

//     try testing.expectEqual(@as(usize, 3), tree.funs.items.len);

//     try testing.expectEqualStrings("main", tree.funs.items[0].name);
//     try testing.expectEqualStrings("foo", tree.funs.items[1].name);
//     try testing.expectEqualStrings("bar", tree.funs.items[2].name);

//     switch (tree.funs.items[0].body) {
//         .Return => |ret_stmt| switch (ret_stmt.returnValue) {
//             .Int => |value| try testing.expectEqual(@as(i64, 1), value),
//         },
//     }

//     switch (tree.funs.items[1].body) {
//         .Return => |ret_stmt| switch (ret_stmt.returnValue) {
//             .Int => |value| try testing.expectEqual(@as(i64, 22), value),
//         },
//     }

//     switch (tree.funs.items[2].body) {
//         .Return => |ret_stmt| switch (ret_stmt.returnValue) {
//             .Int => |value| try testing.expectEqual(@as(i64, 333), value),
//         },
//     }
// }

// test "Function stores name and return statement" {
//     const fun = makeReturnFunction("hello", 99);

//     try testing.expectEqualStrings("hello", fun.name);

//     switch (fun.body) {
//         .Return => |ret_stmt| {
//             switch (ret_stmt.returnValue) {
//                 .Int => |value| try testing.expectEqual(@as(i64, 99), value),
//             }
//         },
//     }
// }

// test "Statement Return holds Expr Int" {
//     const stmt = Statement{
//         .Return = ReturnStatement{
//             .returnValue = Expr{ .Int = 1234 },
//         },
//     };

//     switch (stmt) {
//         .Return => |ret_stmt| {
//             switch (ret_stmt.returnValue) {
//                 .Int => |value| try testing.expectEqual(@as(i64, 1234), value),
//             }
//         },
//     }
// }

// test "Expr Int stores integer value" {
//     const expr = Expr{ .Int = 777 };

//     switch (expr) {
//         .Int => |value| try testing.expectEqual(@as(i64, 777), value),
//     }
// }

// test "rootFun can be assigned and read" {
//     var tree = Tree.init(testing.allocator);
//     defer tree.deinit();

//     tree.rootFun = makeReturnFunction("entry", 5);

//     try testing.expectEqualStrings("entry", tree.rootFun.name);

//     switch (tree.rootFun.body) {
//         .Return => |ret_stmt| {
//             switch (ret_stmt.returnValue) {
//                 .Int => |value| try testing.expectEqual(@as(i64, 5), value),
//             }
//         },
//     }
// }
