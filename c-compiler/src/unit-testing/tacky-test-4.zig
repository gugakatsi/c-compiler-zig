// Ch6 if-else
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
const BinaryOperator = trees.BinaryOperator;
const UnaryOperator = trees.UnaryOperator;
const StatementId = trees.StatementId;

const TempVarRegistry = temps.TempVarRegistry;

fn makeTacky(arena: *std.heap.ArenaAllocator, tree: Tree, reg: *TempVarRegistry) Tacky {
    return Tacky.init(arena, tree, reg);
}

test "tacky if without else emits conditional jump and label" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const cond_id: ExprId = 1;
    const then_id: StatementId = 2;

    try tree.appendExpr(cond_id, .{ .Int = 1 });
    try tree.appendStmnt(then_id, .{
        .Return = ReturnStatement{ .returnValue = .{ .Int = 10 } },
    });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.ifStatementToTackyInstrs(.{
        .cond = cond_id,
        .thenStatement = then_id,
        .elseStatement = null,
    });

    try std.testing.expect(tacky.instructions.items.len >= 4);

    switch (tacky.instructions.items[0]) {
        .Copy => {},
        else => return error.ExpectedCondCopy,
    }

    switch (tacky.instructions.items[1]) {
        .JumpIfZero => {},
        else => return error.ExpectedJumpIfZero,
    }

    var found_return = false;
    var found_label = false;

    for (tacky.instructions.items) |instr| {
        switch (instr) {
            .Return => found_return = true,
            .Label => found_label = true,
            else => {},
        }
    }

    try std.testing.expect(found_return);
    try std.testing.expect(found_label);
}

test "tacky if else emits else label and end label" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const cond_id: ExprId = 1;
    const then_id: StatementId = 2;
    const else_id: StatementId = 3;

    try tree.appendExpr(cond_id, .{ .Int = 1 });

    try tree.appendStmnt(then_id, .{
        .Return = ReturnStatement{ .returnValue = .{ .Int = 10 } },
    });

    try tree.appendStmnt(else_id, .{
        .Return = ReturnStatement{ .returnValue = .{ .Int = 20 } },
    });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.ifStatementToTackyInstrs(.{
        .cond = cond_id,
        .thenStatement = then_id,
        .elseStatement = else_id,
    });

    var label_count: usize = 0;
    var return_count: usize = 0;
    var jump_if_zero_count: usize = 0;
    var jump_count: usize = 0;

    for (tacky.instructions.items) |instr| {
        switch (instr) {
            .Label => label_count += 1,
            .Return => return_count += 1,
            .JumpIfZero => jump_if_zero_count += 1,
            .Jump => jump_count += 1,
            else => {},
        }
    }

    try std.testing.expectEqual(@as(usize, 2), label_count);
    try std.testing.expectEqual(@as(usize, 2), return_count);
    try std.testing.expectEqual(@as(usize, 1), jump_if_zero_count);
    try std.testing.expectEqual(@as(usize, 1), jump_count);
}

test "tacky conditional expression emits branch copies and returns result temp" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const cond_id: ExprId = 1;
    const e1_id: ExprId = 2;
    const e2_id: ExprId = 3;

    try tree.appendExpr(cond_id, .{ .Int = 1 });
    try tree.appendExpr(e1_id, .{ .Int = 11 });
    try tree.appendExpr(e2_id, .{ .Int = 22 });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree, &reg);
    defer tacky.deinit();

    const result = try tacky.exprToTackyInstrs(.{
        .Conditional = .{
            .condition = cond_id,
            .leftExpr = e1_id,
            .rightExpr = e2_id,
        },
    });

    switch (result) {
        .Var => {},
        else => return error.ExpectedConditionalResultTemp,
    }

    var copy_count: usize = 0;
    var label_count: usize = 0;
    var jump_if_zero_count: usize = 0;
    var jump_count: usize = 0;

    for (tacky.instructions.items) |instr| {
        switch (instr) {
            .Copy => copy_count += 1,
            .Label => |label| {
                label_count += 1;
                std.debug.print("LABEL {s}", .{label.identifier});
            },
            .JumpIfZero => jump_if_zero_count += 1,
            .Jump => jump_count += 1,
            else => {},
        }
    }

    try std.testing.expect(copy_count >= 3);
    try std.testing.expectEqual(@as(usize, 2), label_count);
    try std.testing.expectEqual(@as(usize, 1), jump_if_zero_count);
    try std.testing.expectEqual(@as(usize, 1), jump_count);
}

test "tacky nested if else chain emits multiple labels and jumps" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const cond_a: ExprId = 1;
    const cond_b: ExprId = 2;
    const then_a: StatementId = 10;
    const then_b: StatementId = 11;
    const else_b: StatementId = 12;

    try tree.appendExpr(cond_a, .{ .Var = .{ .identifier = "a.0" } });
    try tree.appendExpr(cond_b, .{ .Var = .{ .identifier = "b.0" } });

    try tree.appendStmnt(then_a, .{
        .Return = .{ .returnValue = .{ .Int = 1 } },
    });

    try tree.appendStmnt(then_b, .{
        .Return = .{ .returnValue = .{ .Int = 2 } },
    });

    try tree.appendStmnt(else_b, .{
        .Return = .{ .returnValue = .{ .Int = 3 } },
    });

    const nested_if_id: StatementId = 13;
    try tree.appendStmnt(nested_if_id, .{
        .If = .{
            .cond = cond_b,
            .thenStatement = then_b,
            .elseStatement = else_b,
        },
    });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.ifStatementToTackyInstrs(.{
        .cond = cond_a,
        .thenStatement = then_a,
        .elseStatement = nested_if_id,
    });

    var labels: usize = 0;
    var jumps: usize = 0;
    var jz: usize = 0;
    var returns: usize = 0;

    for (tacky.instructions.items) |instr| {
        switch (instr) {
            .Label => labels += 1,
            .Jump => jumps += 1,
            .JumpIfZero => jz += 1,
            .Return => returns += 1,
            else => {},
        }
    }

    try std.testing.expectEqual(@as(usize, 4), labels);
    try std.testing.expectEqual(@as(usize, 2), jumps);
    try std.testing.expectEqual(@as(usize, 2), jz);
    try std.testing.expectEqual(@as(usize, 3), returns);
}

test "tacky conditional expression used in return" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    var reg = TempVarRegistry{};

    var tree = Tree.init(arena.allocator());

    const cond_id: ExprId = 1;
    const e1_id: ExprId = 2;
    const e2_id: ExprId = 3;

    try tree.appendExpr(cond_id, .{ .Var = .{ .identifier = "x.0" } });
    try tree.appendExpr(e1_id, .{ .Int = 100 });
    try tree.appendExpr(e2_id, .{ .Int = 200 });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .Return = .{
            .returnValue = .{
                .Conditional = .{
                    .condition = cond_id,
                    .leftExpr = e1_id,
                    .rightExpr = e2_id,
                },
            },
        },
    });

    var found_return = false;
    var found_jz = false;
    var label_count: usize = 0;

    for (tacky.instructions.items) |instr| {
        switch (instr) {
            .Return => found_return = true,
            .JumpIfZero => found_jz = true,
            .Label => label_count += 1,
            else => {},
        }
    }

    try std.testing.expect(found_return);
    try std.testing.expect(found_jz);
    try std.testing.expectEqual(@as(usize, 2), label_count);
}
