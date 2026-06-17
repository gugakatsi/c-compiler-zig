const std = @import("std");

const CompilerCore = @import("compiler-core");

const tacky_mod = CompilerCore.tacky;
const ast_mod = CompilerCore.ast;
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

fn makeTacky(arena: *std.heap.ArenaAllocator, tree: Tree) Tacky {
    return Tacky.init(arena, tree);
}

test "expr int becomes constant tacky value" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());
    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree);
    defer tacky.deinit();

    const val = try tacky.exprToTackyInstrs(.{ .Int = 42 });

    switch (val) {
        .Constant => |x| try std.testing.expectEqual(@as(i64, 42), x),
        else => return error.ExpectedConstant,
    }
}

test "expr var becomes tacky var" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());
    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree);
    defer tacky.deinit();

    const val = try tacky.exprToTackyInstrs(.{
        .Var = .{ .identifier = "x.0" },
    });

    switch (val) {
        .Var => |v| try std.testing.expectEqualStrings("x.0", v.name),
        else => return error.ExpectedVar,
    }
}

test "unary expression emits unary instruction" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());

    const inner_id: ExprId = 1;
    try tree.appendExpr(inner_id, .{ .Int = 5 });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree);
    defer tacky.deinit();

    const result = try tacky.exprToTackyInstrs(.{
        .UnaryOp = .{
            .operator = UnaryOperator.NEGATE,
            .expr = inner_id,
        },
    });

    switch (result) {
        .Var => {},
        else => return error.ExpectedTempVar,
    }

    try std.testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Unary => |u| {
            try std.testing.expectEqual(TackyUnaryOperator.NEGATE, u.operator);
            switch (u.src) {
                .Constant => |x| try std.testing.expectEqual(@as(i64, 5), x),
                else => return error.ExpectedConstantSrc,
            }
        },
        else => return error.ExpectedUnaryInstr,
    }
}

test "binary addition emits binary instruction" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());

    const left_id: ExprId = 1;
    const right_id: ExprId = 2;

    try tree.appendExpr(left_id, .{ .Int = 2 });
    try tree.appendExpr(right_id, .{ .Int = 3 });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree);
    defer tacky.deinit();

    _ = try tacky.exprToTackyInstrs(.{
        .BinaryOp = .{
            .operator = BinaryOperator.Add,
            .left = left_id,
            .right = right_id,
        },
    });

    try std.testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .BinaryOp => |b| {
            try std.testing.expectEqual(TackyBinaryOperator.ADDITION, b.operator);
        },
        else => return error.ExpectedBinaryInstr,
    }
}

test "assignment emits copy instruction" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());

    const left_id: ExprId = 1;
    const right_id: ExprId = 2;

    try tree.appendExpr(left_id, .{ .Var = .{ .identifier = "x.0" } });
    try tree.appendExpr(right_id, .{ .Int = 10 });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree);
    defer tacky.deinit();

    const result = try tacky.exprToTackyInstrs(.{
        .Assignment = .{
            .leftExpr = left_id,
            .rightExpr = right_id,
        },
    });

    switch (result) {
        .Var => |v| try std.testing.expectEqualStrings("x.0", v.name),
        else => return error.ExpectedAssignmentDst,
    }

    try std.testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Copy => |copy| {
            switch (copy.src) {
                .Constant => |x| try std.testing.expectEqual(@as(i64, 10), x),
                else => return error.ExpectedCopyConstant,
            }

            switch (copy.dst) {
                .Var => |v| try std.testing.expectEqualStrings("x.0", v.name),
                else => return error.ExpectedCopyDstVar,
            }
        },
        else => return error.ExpectedCopyInstr,
    }
}

test "return statement emits return instruction" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());
    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .Return = ReturnStatement{
            .returnValue = .{ .Int = 7 },
        },
    });

    try std.testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Return => |r| switch (r.val) {
            .Constant => |x| try std.testing.expectEqual(@as(i64, 7), x),
            else => return error.ExpectedReturnConstant,
        },
        else => return error.ExpectedReturnInstr,
    }
}

test "declaration with initializer emits copy" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);

    var tree = Tree.init(arena.allocator());

    const init_id: ExprId = 1;
    try tree.appendExpr(init_id, .{ .Int = 99 });

    tree.rootFun = .{ .name = "main", .body = &[_]BlockItem{} };

    var tacky = makeTacky(&arena, tree);
    defer tacky.deinit();

    try tacky.declarationToTackyInstrs(.{
        .identifier = "x.0",
        .init = init_id,
    });

    try std.testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Copy => |copy| {
            switch (copy.src) {
                .Constant => |x| try std.testing.expectEqual(@as(i64, 99), x),
                else => return error.ExpectedInitConstant,
            }
            switch (copy.dst) {
                .Var => |v| try std.testing.expectEqualStrings("x.0", v.name),
                else => return error.ExpectedDeclDst,
            }
        },
        else => return error.ExpectedCopyInstr,
    }
}
