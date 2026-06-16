// Local vars ch5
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
const TempVarRegistry = temps.TempVarRegistry;

fn makeSemantic(allocator: *std.heap.ArenaAllocator, tree: Tree) SemanticAnalysis {
    const temp_registry: TempVarRegistry = .{};
    return SemanticAnalysis.init(allocator, tree, temp_registry);
}

test "resolve declaration renames variable" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    // defer arena.deinit();

    var tree = Tree.init(arena.allocator());
    tree.rootFun = .{
        .name = "main",
        .body = &[_]BlockItem{},
    };

    var sa = makeSemantic(&arena, tree);
    defer sa.deinit() catch unreachable;

    const decl = Declaration{
        .identifier = "x",
        .init = null,
    };

    const resolved = try sa.resolveDeclaration(decl, &sa.varMap);

    try std.testing.expect(!std.mem.eql(u8, resolved.identifier, "x"));
    try std.testing.expect(sa.varMap.getVar("x") != null);
}

test "reject duplicate variable declaration" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());
    tree.rootFun = .{
        .name = "main",
        .body = &[_]BlockItem{},
    };

    var sa = makeSemantic(&arena, tree);
    // sa.setup();
    defer sa.deinit() catch unreachable;

    _ = try sa.resolveDeclaration(.{ .identifier = "x", .init = null }, &sa.varMap);

    try std.testing.expectError(
        error.DuplicateVariableDeclaration,
        sa.resolveDeclaration(.{ .identifier = "x", .init = null }, &sa.varMap),
    );
}

test "resolve variable expression to unique name" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());
    tree.rootFun = .{
        .name = "main",
        .body = &[_]BlockItem{},
    };

    var sa = makeSemantic(&arena, tree);
    defer sa.deinit() catch unreachable;
    _ = try sa.resolveDeclaration(.{ .identifier = "x", .init = null }, &sa.varMap);

    const resolved = try sa.resolveExpr(.{
        .Var = .{ .identifier = "x" },
    }, &sa.varMap);

    switch (resolved) {
        .Var => |v| {
            try std.testing.expect(!std.mem.eql(u8, v.identifier, "x"));
        },
        else => return error.ExpectedVar,
    }
}

test "reject undeclared variable expression" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());
    tree.rootFun = .{
        .name = "main",
        .body = &[_]BlockItem{},
    };

    var sa = makeSemantic(&arena, tree);
    defer sa.deinit() catch unreachable;

    try std.testing.expectError(
        error.UndeclaredVariable,
        sa.resolveExpr(.{ .Var = .{ .identifier = "x" } }, &sa.varMap),
    );
}

test "resolve declaration initializer" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());

    const expr_id: ExprId = 1;
    try tree.appendExpr(expr_id, .{
        .Var = .{ .identifier = "x" },
    });

    tree.rootFun = .{
        .name = "main",
        .body = &[_]BlockItem{},
    };

    var sa = makeSemantic(&arena, tree);
    defer sa.deinit() catch unreachable;

    _ = try sa.resolveDeclaration(.{ .identifier = "x", .init = null }, &sa.varMap);

    const decl = Declaration{
        .identifier = "y",
        .init = expr_id,
    };

    const resolved_decl = try sa.resolveDeclaration(decl, &sa.varMap);
    try std.testing.expect(resolved_decl.init != null);

    const resolved_expr = sa.transformedAst.getExpr(expr_id).?;
    switch (resolved_expr) {
        .Var => |v| {
            try std.testing.expect(!std.mem.eql(u8, v.identifier, "x"));
        },
        else => return error.ExpectedResolvedVar,
    }
}

test "resolve assignment expression" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());

    const left_id: ExprId = 1;
    const right_id: ExprId = 2;

    try tree.appendExpr(left_id, .{ .Var = .{ .identifier = "x" } });
    try tree.appendExpr(right_id, .{ .Int = 10 });

    tree.rootFun = .{
        .name = "main",
        .body = &[_]BlockItem{},
    };

    var sa = makeSemantic(&arena, tree);
    defer sa.deinit() catch unreachable;

    _ = try sa.resolveDeclaration(.{ .identifier = "x", .init = null }, &sa.varMap);

    const resolved = try sa.resolveExpr(.{
        .Assignment = .{
            .leftExpr = left_id,
            .rightExpr = right_id,
        },
    }, &sa.varMap);

    switch (resolved) {
        .Assignment => {},
        else => return error.ExpectedAssignment,
    }

    const resolved_left = sa.transformedAst.getExpr(left_id).?;
    switch (resolved_left) {
        .Var => |v| {
            try std.testing.expect(!std.mem.eql(u8, v.identifier, "x"));
        },
        else => return error.ExpectedResolvedLeftVar,
    }
}

test "reject invalid assignment lvalue" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());

    const left_id: ExprId = 1;
    const right_id: ExprId = 2;

    try tree.appendExpr(left_id, .{ .Int = 1 });
    try tree.appendExpr(right_id, .{ .Int = 2 });

    tree.rootFun = .{
        .name = "main",
        .body = &[_]BlockItem{},
    };

    var sa = makeSemantic(&arena, tree);
    defer sa.deinit() catch unreachable;

    try std.testing.expectError(
        error.InvalidLvalue,
        sa.resolveExpr(.{
            .Assignment = .{
                .leftExpr = left_id,
                .rightExpr = right_id,
            },
        }, &sa.varMap),
    );
}
