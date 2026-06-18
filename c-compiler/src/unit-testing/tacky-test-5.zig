// Ch7 Cpmnd Stmnts
const std = @import("std");

const CompilerCore = @import("compiler-core");
const tacky_mod = CompilerCore.tacky;
const ast_mod = CompilerCore.ast;
const temps = CompilerCore.tempRegistries;
const trees = ast_mod;

const Tacky = tacky_mod.Tacky;
const TackyInstr = tacky_mod.TackyInstr;
const TackyVal = tacky_mod.TackyVal;
const TackyBinaryOperator = tacky_mod.TackyBinaryOperator;
const TackyUnaryOperator = tacky_mod.TackyUnaryOperator;

const Tree = trees.Tree;
const Function = trees.Function;
const BlockItem = trees.BlockItem;
const Statement = trees.Statement;
const ReturnStatement = trees.ReturnStatement;
const Declaration = trees.Declaration;
const Expr = trees.Expr;
const ExprId = trees.ExprId;
const BlockId = trees.BlockId;
const BinaryOperator = trees.BinaryOperator;
const UnaryOperator = trees.UnaryOperator;
const StatementId = trees.StatementId;

const TempVarRegistry = temps.TempVarRegistry;

fn makeEmptyTree(allocator: std.mem.Allocator) Tree {
    var tree = Tree.init(allocator);
    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = &[_]BlockItem{} },
    };
    return tree;
}

test "tacky compound emits instructions for block items" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = makeEmptyTree(arena.allocator());

    const init_id: ExprId = 1;
    const block_id: BlockId = 10;

    try tree.appendExpr(init_id, .{ .Int = 42 });

    try tree.appendBlock(block_id, .{
        .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .declaration = .{ .identifier = "x.0", .init = init_id } },
            .{ .statement = .{ .Return = .{ .returnValue = .{ .Var = .{ .identifier = "x.0" } } } } },
        }),
    });

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .Compound = .{ .block = block_id },
    });

    try std.testing.expectEqual(@as(usize, 2), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Copy => |copy| {
            switch (copy.src) {
                .Constant => |v| try std.testing.expectEqual(@as(i64, 42), v),
                else => return error.ExpectedConstantCopySrc,
            }

            switch (copy.dst) {
                .Var => |v| try std.testing.expectEqualStrings("x.0", v.name),
                else => return error.ExpectedVarCopyDst,
            }
        },
        else => return error.ExpectedCopy,
    }

    switch (tacky.instructions.items[1]) {
        .Return => |ret| switch (ret.val) {
            .Var => |v| try std.testing.expectEqualStrings("x.0", v.name),
            else => return error.ExpectedVarReturn,
        },
        else => return error.ExpectedReturn,
    }
}

test "tacky nested compound emits inner block instructions" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = makeEmptyTree(arena.allocator());

    const inner_block_id: BlockId = 10;
    const outer_block_id: BlockId = 11;
    const expr_id: ExprId = 1;

    try tree.appendExpr(expr_id, .{ .Int = 5 });

    try tree.appendBlock(inner_block_id, .{
        .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .declaration = .{ .identifier = "x.0", .init = expr_id } },
        }),
    });

    try tree.appendBlock(outer_block_id, .{
        .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{ .Compound = .{ .block = inner_block_id } } },
            .{ .statement = .{ .Return = .{ .returnValue = .{ .Var = .{ .identifier = "x.0" } } } } },
        }),
    });

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .Compound = .{ .block = outer_block_id },
    });

    try std.testing.expectEqual(@as(usize, 2), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Copy => {},
        else => return error.ExpectedInnerCopy,
    }

    switch (tacky.instructions.items[1]) {
        .Return => {},
        else => return error.ExpectedOuterReturn,
    }
}

test "tacky if with compound then body" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = makeEmptyTree(arena.allocator());

    const cond_id: ExprId = 1;
    const then_block_id: BlockId = 2;
    const then_stmt_id: StatementId = 3;

    try tree.appendExpr(cond_id, .{ .Int = 1 });

    try tree.appendBlock(then_block_id, .{
        .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{ .Return = .{ .returnValue = .{ .Int = 9 } } } },
        }),
    });

    try tree.appendStmnt(then_stmt_id, .{
        .Compound = .{ .block = then_block_id },
    });

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .If = .{
            .cond = cond_id,
            .thenStatement = then_stmt_id,
            .elseStatement = null,
        },
    });

    var has_jz = false;
    var has_label = false;
    var has_return = false;

    for (tacky.instructions.items) |instr| {
        switch (instr) {
            .JumpIfZero => has_jz = true,
            .Label => has_label = true,
            .Return => has_return = true,
            else => {},
        }
    }

    try std.testing.expect(has_jz);
    try std.testing.expect(has_label);
    try std.testing.expect(has_return);
}

test "tacky if else with compound bodies" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = makeEmptyTree(arena.allocator());

    const cond_id: ExprId = 1;
    const then_block_id: BlockId = 2;
    const else_block_id: BlockId = 3;
    const then_stmt_id: StatementId = 4;
    const else_stmt_id: StatementId = 5;

    try tree.appendExpr(cond_id, .{ .Int = 0 });

    try tree.appendBlock(then_block_id, .{
        .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{ .Return = .{ .returnValue = .{ .Int = 1 } } } },
        }),
    });

    try tree.appendBlock(else_block_id, .{
        .items = try arena.allocator().dupe(BlockItem, &[_]BlockItem{
            .{ .statement = .{ .Return = .{ .returnValue = .{ .Int = 2 } } } },
        }),
    });

    try tree.appendStmnt(then_stmt_id, .{ .Compound = .{ .block = then_block_id } });
    try tree.appendStmnt(else_stmt_id, .{ .Compound = .{ .block = else_block_id } });

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .If = .{
            .cond = cond_id,
            .thenStatement = then_stmt_id,
            .elseStatement = else_stmt_id,
        },
    });

    var label_count: usize = 0;
    var return_count: usize = 0;
    var jz_count: usize = 0;
    var jump_count: usize = 0;

    for (tacky.instructions.items) |instr| {
        switch (instr) {
            .Label => label_count += 1,
            .Return => return_count += 1,
            .JumpIfZero => jz_count += 1,
            .Jump => jump_count += 1,
            else => {},
        }
    }

    try std.testing.expectEqual(@as(usize, 2), label_count);
    try std.testing.expectEqual(@as(usize, 2), return_count);
    try std.testing.expectEqual(@as(usize, 1), jz_count);
    try std.testing.expectEqual(@as(usize, 1), jump_count);
}

test "tacky compound missing block errors" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    const tree = makeEmptyTree(arena.allocator());

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try std.testing.expectError(
        error.TackyMissingBlock,
        tacky.statementToTackyInstrs(.{
            .Compound = .{ .block = 999 },
        }),
    );
}
