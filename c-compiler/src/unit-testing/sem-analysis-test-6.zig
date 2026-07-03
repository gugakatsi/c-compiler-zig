// ch8 loops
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

fn makeSa(arena: *std.heap.ArenaAllocator, tree: Tree, reg: *TempVarRegistry) SemanticAnalysis {
    return SemanticAnalysis.init(arena, tree, reg);
}

fn emptyItems(allocator: std.mem.Allocator) ![]BlockItem {
    return try allocator.dupe(BlockItem, &[_]BlockItem{});
}

test "break outside loop is rejected" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());

    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{ .Break = .{ .labelIdentifier = "" } } },
        }) },
    };

    var sa = makeSa(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    try std.testing.expectError(error.BreakStatementOutsideOfLoop, sa.resolve());
}

test "continue outside loop is rejected" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());

    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{ .Continue = .{ .labelIdentifier = "" } } },
        }) },
    };

    var sa = makeSa(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    try std.testing.expectError(error.ContinueStatementOutsideOfLoop, sa.resolve());
}

test "while labels break inside body" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());

    const cond_id: ExprId = 1;
    const body_id: StatementId = 2;

    try tree.appendExpr(cond_id, .{ .Int = 1 });
    try tree.appendStmnt(body_id, .{ .Break = .{ .labelIdentifier = "" } });

    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{
                .While = .{
                    .labelIdentifier = "",
                    .condition = cond_id,
                    .body = body_id,
                },
            } },
        }) },
    };

    var sa = makeSa(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    try sa.resolve();

    const labeled_body = sa.transformedAst.getStmnt(body_id).?;

    switch (labeled_body) {
        .Break => |br| {
            try std.testing.expect(br.labelIdentifier.len > 0);
            try std.testing.expect(std.mem.startsWith(u8, br.labelIdentifier, "while"));
        },
        else => return error.ExpectedLabeledBreak,
    }
}

test "while labels continue inside body" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());

    const cond_id: ExprId = 1;
    const body_id: StatementId = 2;

    try tree.appendExpr(cond_id, .{ .Int = 1 });
    try tree.appendStmnt(body_id, .{ .Continue = .{ .labelIdentifier = "" } });

    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{
                .While = .{
                    .labelIdentifier = "",
                    .condition = cond_id,
                    .body = body_id,
                },
            } },
        }) },
    };

    var sa = makeSa(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    try sa.resolve();

    const labeled_body = sa.transformedAst.getStmnt(body_id).?;

    switch (labeled_body) {
        .Continue => |cont| {
            try std.testing.expect(cont.labelIdentifier.len > 0);
            try std.testing.expect(std.mem.startsWith(u8, cont.labelIdentifier, "while"));
        },
        else => return error.ExpectedLabeledContinue,
    }
}

test "break inside if inside while gets while label" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());

    const loop_cond: ExprId = 1;
    const if_cond: ExprId = 2;
    const if_then_id: StatementId = 3;
    const loop_body_id: StatementId = 4;

    try tree.appendExpr(loop_cond, .{ .Int = 1 });
    try tree.appendExpr(if_cond, .{ .Int = 1 });

    try tree.appendStmnt(if_then_id, .{ .Break = .{ .labelIdentifier = "" } });
    try tree.appendStmnt(loop_body_id, .{
        .If = .{
            .cond = if_cond,
            .thenStatement = if_then_id,
            .elseStatement = null,
        },
    });

    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{
                .While = .{
                    .labelIdentifier = "",
                    .condition = loop_cond,
                    .body = loop_body_id,
                },
            } },
        }) },
    };

    var sa = makeSa(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    try sa.resolve();

    const labeled_then = sa.transformedAst.getStmnt(if_then_id).?;

    switch (labeled_then) {
        .Break => |br| {
            try std.testing.expect(std.mem.startsWith(u8, br.labelIdentifier, "while"));
        },
        else => return error.ExpectedBreak,
    }
}

test "break inside compound inside for gets for label" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());

    const cond_id: ExprId = 1;
    const block_id: BlockId = 2;
    const body_id: StatementId = 3;

    try tree.appendExpr(cond_id, .{ .Int = 1 });

    try tree.appendBlock(block_id, .{
        .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{ .Break = .{ .labelIdentifier = "" } } },
        }),
    });

    try tree.appendStmnt(body_id, .{ .Compound = .{ .block = block_id } });

    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{
                .For = .{
                    .labelIdentifier = "",
                    .init = .{ .InitExpr = .{ .expr = null } },
                    .condition = cond_id,
                    .exp = null,
                    .body = body_id,
                },
            } },
        }) },
    };

    var sa = makeSa(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    try sa.resolve();

    const labeled_block = sa.transformedAst.getBlock(block_id).?;
    switch (labeled_block.items[0]) {
        .statement => |stmt| switch (stmt) {
            .Break => |br| {
                try std.testing.expect(std.mem.startsWith(u8, br.labelIdentifier, "for"));
            },
            else => return error.ExpectedBreak,
        },
        else => return error.ExpectedStatement,
    }
}

test "for init declaration is renamed" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());

    const body_id: StatementId = 1;

    try tree.appendStmnt(body_id, Statement.Null);

    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{
                .For = .{
                    .labelIdentifier = "",
                    .init = .{
                        .Declaration = .{
                            .decl = .{ .identifier = "i", .init = null },
                        },
                    },
                    .condition = null,
                    .exp = null,
                    .body = body_id,
                },
            } },
        }) },
    };

    var sa = makeSa(&arena, tree, &reg);
    defer sa.deinit() catch unreachable;

    try sa.resolve();

    switch (sa.transformedAst.rootFun.body.items[0]) {
        .statement => |stmt| switch (stmt) {
            .For => |for_stmt| switch (for_stmt.init) {
                .Declaration => |init_decl| {
                    try std.testing.expect(!std.mem.eql(u8, init_decl.decl.identifier, "i"));
                    try std.testing.expect(std.mem.startsWith(u8, init_decl.decl.identifier, "i"));
                },
                else => return error.ExpectedInitDecl,
            },
            else => return error.ExpectedFor,
        },
        else => return error.ExpectedStatement,
    }
}
