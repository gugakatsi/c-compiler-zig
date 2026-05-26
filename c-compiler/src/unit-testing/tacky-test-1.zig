// BinaryOps test
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");

const tacky_mod = CompilerCore.tacky;
const ast_mod = CompilerCore.ast;

const Tacky = tacky_mod.Tacky;
const TackyVal = tacky_mod.TackyVal;
const TackyInstr = tacky_mod.TackyInstr;
const TackyUnaryOperator = tacky_mod.TackyUnaryOperator;
const TackyBinaryOperator = tacky_mod.TackyBinaryOperator;
const TempVarRegistry = tacky_mod.TempVarRegistry;

const Tree = ast_mod.Tree;
const Expr = ast_mod.Expr;
const Statement = ast_mod.Statement;
const ReturnStatement = ast_mod.ReturnStatement;
const UnaryOperator = ast_mod.UnaryOperator;
const BinaryOperator = ast_mod.BinaryOperator;

fn makeReturnIntTree(allocator: std.mem.Allocator, value: i64) Tree {
    var tree = Tree.init(allocator);
    tree.rootFun = .{
        .name = "main",
        .body = .{
            .Return = .{
                .returnValue = .{ .Int = value },
            },
        },
    };
    return tree;
}

test "TempVarRegistry generates sequential temp names" {
    var reg = TempVarRegistry{};

    const a = try reg.getTempVarName(testing.allocator);
    defer testing.allocator.free(a);

    const b = try reg.getTempVarName(testing.allocator);
    defer testing.allocator.free(b);

    try testing.expectEqualStrings("tmp.1", a);
    try testing.expectEqualStrings("tmp.2", b);
}

test "convertUnaryOperator maps operators" {
    var tree = makeReturnIntTree(testing.allocator, 1);
    defer tree.deinit();

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    try testing.expectEqual(
        TackyUnaryOperator.NEGATE,
        try tacky.convertUnaryOperator(.NEGATE),
    );

    try testing.expectEqual(
        TackyUnaryOperator.COMPLEMENT,
        try tacky.convertUnaryOperator(.COMPLEMENT),
    );
}

test "convertUnaryOperator rejects decrement" {
    var tree = makeReturnIntTree(testing.allocator, 1);
    defer tree.deinit();

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    try testing.expectError(
        error.TackyErrorNoDecrementOperatorSupported,
        tacky.convertUnaryOperator(.DECREMENT),
    );
}

test "convertBinaryOperator maps all binary operators" {
    var tree = makeReturnIntTree(testing.allocator, 1);
    defer tree.deinit();

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    try testing.expectEqual(TackyBinaryOperator.ADDITION, try tacky.convertBinaryOperator(.Add));
    try testing.expectEqual(TackyBinaryOperator.SUBSTRACT, try tacky.convertBinaryOperator(.Subtract));
    try testing.expectEqual(TackyBinaryOperator.MULTIPLY, try tacky.convertBinaryOperator(.Multiply));
    try testing.expectEqual(TackyBinaryOperator.DIVIDE, try tacky.convertBinaryOperator(.Divide));
    try testing.expectEqual(TackyBinaryOperator.REMAINDER, try tacky.convertBinaryOperator(.Remainder));
}

test "exprToTackyInstrs int returns constant and emits no instructions" {
    var tree = makeReturnIntTree(testing.allocator, 123);
    defer tree.deinit();

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    const val = try tacky.exprToTackyInstrs(.{ .Int = 123 });

    switch (val) {
        .Constant => |n| try testing.expectEqual(@as(i64, 123), n),
        else => return error.ExpectedConstant,
    }

    try testing.expectEqual(@as(usize, 0), tacky.instructions.items.len);
}

test "convertToTacky lowers return int" {
    var tree = makeReturnIntTree(testing.allocator, 88);
    defer tree.deinit();

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    try tacky.convertToTacky();

    const program = tacky.tackyProgramOutput orelse return error.ExpectedProgram;
    try testing.expectEqualStrings("main", program.function.identifier);
    try testing.expectEqual(@as(usize, 1), program.function.body.len);

    switch (program.function.body[0]) {
        .Return => |ret| switch (ret.val) {
            .Constant => |n| try testing.expectEqual(@as(i64, 88), n),
            else => return error.ExpectedConstantReturn,
        },
        else => return error.ExpectedReturn,
    }
}

test "exprToTackyInstrs unary negate emits Unary instruction" {
    var tree = Tree.init(testing.allocator);
    defer tree.deinit();

    const child_id: u64 = 1;
    try tree.appendExpr(child_id, .{ .Int = 5 });

    const expr = Expr{
        .UnaryOp = .{
            .operator = .NEGATE,
            .expr = child_id,
        },
    };

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    const result = try tacky.exprToTackyInstrs(expr);

    switch (result) {
        .Var => |v| try testing.expectEqualStrings("tmp.1", v.name),
        else => return error.ExpectedTempVar,
    }

    try testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Unary => |u| {
            try testing.expectEqual(TackyUnaryOperator.NEGATE, u.operator);

            switch (u.src) {
                .Constant => |n| try testing.expectEqual(@as(i64, 5), n),
                else => return error.ExpectedConstantSrc,
            }

            switch (u.dst) {
                .Var => |v| try testing.expectEqualStrings("tmp.1", v.name),
                else => return error.ExpectedVarDst,
            }
        },
        else => return error.ExpectedUnaryInstr,
    }
}

test "exprToTackyInstrs binary add emits BinaryOp instruction" {
    var tree = Tree.init(testing.allocator);
    defer tree.deinit();

    const left_id: u64 = 1;
    const right_id: u64 = 2;

    try tree.appendExpr(left_id, .{ .Int = 10 });
    try tree.appendExpr(right_id, .{ .Int = 20 });

    const expr = Expr{
        .BinaryOp = .{
            .operator = .Add,
            .left = left_id,
            .right = right_id,
        },
    };

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    const result = try tacky.exprToTackyInstrs(expr);

    switch (result) {
        .Var => |v| try testing.expectEqualStrings("tmp.1", v.name),
        else => return error.ExpectedTempVar,
    }

    try testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .BinaryOp => |b| {
            try testing.expectEqual(TackyBinaryOperator.ADDITION, b.operator);

            switch (b.src1) {
                .Constant => |n| try testing.expectEqual(@as(i64, 10), n),
                else => return error.ExpectedConstantSrc1,
            }

            switch (b.src2) {
                .Constant => |n| try testing.expectEqual(@as(i64, 20), n),
                else => return error.ExpectedConstantSrc2,
            }

            switch (b.dst) {
                .Var => |v| try testing.expectEqualStrings("tmp.1", v.name),
                else => return error.ExpectedVarDst,
            }
        },
        else => return error.ExpectedBinaryInstr,
    }
}

test "exprToTackyInstrs binary with nested multiply before add emits two instructions" {
    var tree = Tree.init(testing.allocator);
    defer tree.deinit();

    const two_id: u64 = 1;
    const three_id: u64 = 2;
    const mul_id: u64 = 3;
    const one_id: u64 = 4;

    try tree.appendExpr(two_id, .{ .Int = 2 });
    try tree.appendExpr(three_id, .{ .Int = 3 });

    try tree.appendExpr(mul_id, .{
        .BinaryOp = .{
            .operator = .Multiply,
            .left = two_id,
            .right = three_id,
        },
    });

    try tree.appendExpr(one_id, .{ .Int = 1 });

    const expr = Expr{
        .BinaryOp = .{
            .operator = .Add,
            .left = one_id,
            .right = mul_id,
        },
    };

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    _ = try tacky.exprToTackyInstrs(expr);

    try testing.expectEqual(@as(usize, 2), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .BinaryOp => |b| try testing.expectEqual(TackyBinaryOperator.MULTIPLY, b.operator),
        else => return error.ExpectedMultiplyInstr,
    }

    switch (tacky.instructions.items[1]) {
        .BinaryOp => |b| try testing.expectEqual(TackyBinaryOperator.ADDITION, b.operator),
        else => return error.ExpectedAddInstr,
    }
}

test "exprToTackyInstrs errors on missing unary expr id" {
    var tree = Tree.init(testing.allocator);
    defer tree.deinit();

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    const expr = Expr{
        .UnaryOp = .{
            .operator = .NEGATE,
            .expr = 999,
        },
    };

    try testing.expectError(
        error.TackyErrorNoExprWithIdDuringUnaryOp,
        tacky.exprToTackyInstrs(expr),
    );
}

test "exprToTackyInstrs errors on missing binary expr id" {
    var tree = Tree.init(testing.allocator);
    defer tree.deinit();

    try tree.appendExpr(1, .{ .Int = 1 });

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    const expr = Expr{
        .BinaryOp = .{
            .operator = .Add,
            .left = 1,
            .right = 404,
        },
    };

    try testing.expectError(
        error.TackyErrorNoExprWithIdDuringBinaryOp,
        tacky.exprToTackyInstrs(expr),
    );
}
