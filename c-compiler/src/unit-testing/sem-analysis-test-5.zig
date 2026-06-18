// ch7 comp statements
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
const BlockId = trees.BlockId;
const StatementId = trees.StatementId;
const TempVarRegistry = temps.TempVarRegistry;

test "compound allows shadowing outer variable" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const block_id: BlockId = 1;
    try tree.appendBlock(block_id, .{
        .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .declaration = .{ .identifier = "x", .init = null } },
        }),
    });

    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{}) },
    };

    var sa = SemanticAnalysis.init(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    _ = try sa.resolveDeclaration(.{ .identifier = "x", .init = null }, &sa.varMap);

    const resolved = try sa.resolveStatement(.{
        .Compound = .{ .block = block_id },
    }, &sa.varMap);

    switch (resolved) {
        .Compound => {},
        else => return error.ExpectedCompound,
    }

    const resolved_block = sa.transformedAst.getBlock(block_id).?;
    try std.testing.expectEqual(@as(usize, 1), resolved_block.items.len);

    switch (resolved_block.items[0]) {
        .declaration => |decl| {
            try std.testing.expect(!std.mem.eql(u8, decl.identifier, "x"));
        },
        else => return error.ExpectedDeclaration,
    }
}

test "compound rejects duplicate declaration in same block" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const block_id: BlockId = 1;
    try tree.appendBlock(block_id, .{
        .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .declaration = .{ .identifier = "x", .init = null } },
            .{ .declaration = .{ .identifier = "x", .init = null } },
        }),
    });

    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{}) },
    };

    var sa = SemanticAnalysis.init(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    try std.testing.expectError(
        error.DuplicateVariableDeclaration,
        sa.resolveStatement(.{ .Compound = .{ .block = block_id } }, &sa.varMap),
    );
}

test "variable declared in compound is not visible outside" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const block_id: BlockId = 1;
    try tree.appendBlock(block_id, .{
        .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .declaration = .{ .identifier = "x", .init = null } },
        }),
    });

    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{}) },
    };

    var sa = SemanticAnalysis.init(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    _ = try sa.resolveStatement(.{ .Compound = .{ .block = block_id } }, &sa.varMap);

    try std.testing.expectError(
        error.UndeclaredVariable,
        sa.resolveExpr(.{ .Var = .{ .identifier = "x" } }, &sa.varMap),
    );
}

test "compound expression resolves outer variable" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const expr_id: ExprId = 1;
    const block_id: BlockId = 2;

    try tree.appendExpr(expr_id, .{ .Var = .{ .identifier = "x" } });

    try tree.appendBlock(block_id, .{
        .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{ .Expression = .{ .Var = .{ .identifier = "x" } } } },
        }),
    });

    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{}) },
    };

    var sa = SemanticAnalysis.init(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    const outer_decl = try sa.resolveDeclaration(.{ .identifier = "x", .init = null }, &sa.varMap);
    _ = try sa.resolveStatement(.{ .Compound = .{ .block = block_id } }, &sa.varMap);

    const resolved_block = sa.transformedAst.getBlock(block_id).?;
    switch (resolved_block.items[0]) {
        .statement => |stmt| switch (stmt) {
            .Expression => |expr| switch (expr) {
                .Var => |v| try std.testing.expectEqualStrings(outer_decl.identifier, v.identifier),
                else => return error.ExpectedVar,
            },
            else => return error.ExpectedExpression,
        },
        else => return error.ExpectedStatement,
    }
}
