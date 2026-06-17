// ch6 if-else
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");

const Lexer = CompilerCore.lexer.Lexer;
const tokens_mod = CompilerCore.tokens;
const ast_mod = CompilerCore.ast;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

const parser_mod = CompilerCore.parser;

const Parser = parser_mod.Parser;
const Expr = ast_mod.Expr;
const BinaryOperator = ast_mod.BinaryOperator;
const UnaryOperator = ast_mod.UnaryOperator;

const sem = CompilerCore.semAnalysis;
const trees = ast_mod;
const temps = CompilerCore.tempRegistries;

const SemanticAnalysis = sem.SemanticAnalysis;
const VariableMap = sem.VariableMap;

const Tree = trees.Tree;
const Function = trees.Function;
const BlockItem = trees.BlockItem;
const Statement = trees.Statement;
const ReturnStatement = trees.ReturnStatement;
const Declaration = trees.Declaration;
const ExprId = trees.ExprId;
const StatementId = trees.StatementId;
const TempVarRegistry = temps.TempVarRegistry;

test "resolve conditional expression resolves all branches" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const cond_id: ExprId = 1;
    const left_id: ExprId = 2;
    const right_id: ExprId = 3;

    try tree.appendExpr(cond_id, .{ .Var = .{ .identifier = "x" } });
    try tree.appendExpr(left_id, .{ .Var = .{ .identifier = "y" } });
    try tree.appendExpr(right_id, .{ .Var = .{ .identifier = "z" } });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var sa = SemanticAnalysis.init(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    _ = try sa.resolveDeclaration(.{ .identifier = "x", .init = null }, &sa.varMap);
    _ = try sa.resolveDeclaration(.{ .identifier = "y", .init = null }, &sa.varMap);
    _ = try sa.resolveDeclaration(.{ .identifier = "z", .init = null }, &sa.varMap);

    _ = try sa.resolveExpr(.{
        .Conditional = .{
            .condition = cond_id,
            .leftExpr = left_id,
            .rightExpr = right_id,
        },
    }, &sa.varMap);

    inline for (.{ cond_id, left_id, right_id }) |id| {
        const resolved = sa.transformedAst.getExpr(id).?;
        switch (resolved) {
            .Var => |v| try std.testing.expect(std.mem.indexOf(u8, v.identifier, ".") != null),
            else => return error.ExpectedResolvedVar,
        }
    }
}

test "resolve if statement resolves condition and branches" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const cond_id: ExprId = 1;
    const ret_expr_id: ExprId = 2;
    const then_id: StatementId = 10;

    try tree.appendExpr(cond_id, .{ .Var = .{ .identifier = "x" } });
    try tree.appendExpr(ret_expr_id, .{ .Var = .{ .identifier = "x" } });

    try tree.appendStmnt(then_id, .{
        .Return = .{ .returnValue = .{ .Var = .{ .identifier = "x" } } },
    });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var sa = SemanticAnalysis.init(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    _ = try sa.resolveDeclaration(.{ .identifier = "x", .init = null }, &sa.varMap);

    const resolved = try sa.resolveStatement(.{
        .If = .{
            .cond = cond_id,
            .thenStatement = then_id,
            .elseStatement = null,
        },
    }, &sa.varMap);

    switch (resolved) {
        .If => |if_stmt| {
            try std.testing.expectEqual(cond_id, if_stmt.cond);
            try std.testing.expectEqual(then_id, if_stmt.thenStatement);
            try std.testing.expect(if_stmt.elseStatement == null);
        },
        else => return error.ExpectedIf,
    }

    const resolved_cond = sa.transformedAst.getExpr(cond_id).?;
    switch (resolved_cond) {
        .Var => |v| try std.testing.expect(std.mem.indexOf(u8, v.identifier, ".") != null),
        else => return error.ExpectedResolvedCond,
    }

    try std.testing.expect(sa.transformedAst.getStmnt(then_id) != null);
}

test "resolve if else resolves both statement ids" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const cond_id: ExprId = 1;
    const then_id: StatementId = 10;
    const else_id: StatementId = 11;

    try tree.appendExpr(cond_id, .{ .Var = .{ .identifier = "x" } });

    try tree.appendStmnt(then_id, .{
        .Return = .{ .returnValue = .{ .Int = 1 } },
    });

    try tree.appendStmnt(else_id, .{
        .Return = .{ .returnValue = .{ .Int = 2 } },
    });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var sa = SemanticAnalysis.init(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    _ = try sa.resolveDeclaration(.{ .identifier = "x", .init = null }, &sa.varMap);

    _ = try sa.resolveStatement(.{
        .If = .{
            .cond = cond_id,
            .thenStatement = then_id,
            .elseStatement = else_id,
        },
    }, &sa.varMap);

    try std.testing.expect(sa.transformedAst.getStmnt(then_id) != null);
    try std.testing.expect(sa.transformedAst.getStmnt(else_id) != null);
}
