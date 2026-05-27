// logical and rltnl ops
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");

const tacky_mod = CompilerCore.tacky;
const ast_mod = CompilerCore.ast;

const Tacky = tacky_mod.Tacky;
const TackyInstr = tacky_mod.TackyInstr;
const TackyBinaryOperator = tacky_mod.TackyBinaryOperator;
const TackyUnaryOperator = tacky_mod.TackyUnaryOperator;
const TempVarRegistry = tacky_mod.TempVarRegistry;
const LabelVarRegistry = tacky_mod.LabelVarRegistry;

const Tree = ast_mod.Tree;
const Expr = ast_mod.Expr;
const BinaryOperator = ast_mod.BinaryOperator;
const UnaryOperator = ast_mod.UnaryOperator;

test "TempVarRegistry generates sequential temp vars" {
    var reg = TempVarRegistry{};

    const a = try reg.getTempVarName(testing.allocator);
    defer testing.allocator.free(a);

    const b = try reg.getTempVarName(testing.allocator);
    defer testing.allocator.free(b);

    try testing.expectEqualStrings("tmp.1", a);
    try testing.expectEqualStrings("tmp.2", b);
}

test "LabelVarRegistry generates labels" {
    var reg = LabelVarRegistry{};

    const f = try reg.getLabelForFalse(testing.allocator);
    defer testing.allocator.free(f);

    const e = try reg.getLabelForEnd(testing.allocator);
    defer testing.allocator.free(e);

    const t = try reg.getLabelForTrue(testing.allocator);
    defer testing.allocator.free(t);

    try testing.expectEqualStrings("false_Label_1", f);
    try testing.expectEqualStrings("end_Label_2", e);
    try testing.expectEqualStrings("true_Label_3", t);
}

test "convertUnaryOperator maps logical not" {
    var tree = Tree.init(testing.allocator);
    defer tree.deinit();

    var t = Tacky.init(testing.allocator, tree);
    defer t.deinit();

    try testing.expectEqual(TackyUnaryOperator.NOT, try t.convertUnaryOperator(.NOT));
    try testing.expectEqual(TackyUnaryOperator.NEGATE, try t.convertUnaryOperator(.NEGATE));
    try testing.expectEqual(TackyUnaryOperator.COMPLEMENT, try t.convertUnaryOperator(.COMPLEMENT));
}

test "convertBinaryOperator maps logical and relational operators" {
    var tree = Tree.init(testing.allocator);
    defer tree.deinit();

    var t = Tacky.init(testing.allocator, tree);
    defer t.deinit();

    try testing.expectEqual(TackyBinaryOperator.AND, try t.convertBinaryOperator(.And));
    try testing.expectEqual(TackyBinaryOperator.OR, try t.convertBinaryOperator(.Or));
    try testing.expectEqual(TackyBinaryOperator.EQUAL, try t.convertBinaryOperator(.Equal));
    try testing.expectEqual(TackyBinaryOperator.NOT_EQUAL, try t.convertBinaryOperator(.NotEqual));
    try testing.expectEqual(TackyBinaryOperator.LESS_THAN, try t.convertBinaryOperator(.LessThan));
    try testing.expectEqual(TackyBinaryOperator.LESS_OR_EQUAL, try t.convertBinaryOperator(.LessOrEqual));
    try testing.expectEqual(TackyBinaryOperator.GREATER_THAN, try t.convertBinaryOperator(.GreaterThan));
    try testing.expectEqual(TackyBinaryOperator.GREATER_OR_EQUAL, try t.convertBinaryOperator(.GreaterOrEqual));
}

test "exprToTackyInstrs lowers relational less-than to BinaryOp" {
    var tree = Tree.init(testing.allocator);
    defer tree.deinit();

    try tree.appendExpr(1, .{ .Int = 1 });
    try tree.appendExpr(2, .{ .Int = 2 });

    var t = Tacky.init(testing.allocator, tree);
    defer t.deinit();

    const result = try t.exprToTackyInstrs(.{
        .BinaryOp = .{
            .operator = .LessThan,
            .left = 1,
            .right = 2,
        },
    });

    switch (result) {
        .Var => |v| try testing.expectEqualStrings("tmp.1", v.name),
        else => return error.ExpectedVar,
    }

    try testing.expectEqual(@as(usize, 1), t.instructions.items.len);

    switch (t.instructions.items[0]) {
        .BinaryOp => |b| {
            try testing.expectEqual(TackyBinaryOperator.LESS_THAN, b.operator);

            switch (b.src1) {
                .Constant => |n| try testing.expectEqual(@as(i64, 1), n),
                else => return error.ExpectedConstant1,
            }

            switch (b.src2) {
                .Constant => |n| try testing.expectEqual(@as(i64, 2), n),
                else => return error.ExpectedConstant2,
            }
        },
        else => return error.ExpectedBinaryOp,
    }
}

test "exprToTackyInstrs lowers logical NOT to Unary" {
    var tree = Tree.init(testing.allocator);
    defer tree.deinit();

    try tree.appendExpr(1, .{ .Int = 0 });

    var t = Tacky.init(testing.allocator, tree);
    defer t.deinit();

    _ = try t.exprToTackyInstrs(.{
        .UnaryOp = .{
            .operator = .NOT,
            .expr = 1,
        },
    });

    try testing.expectEqual(@as(usize, 1), t.instructions.items.len);

    switch (t.instructions.items[0]) {
        .Unary => |u| try testing.expectEqual(TackyUnaryOperator.NOT, u.operator),
        else => return error.ExpectedUnary,
    }
}

test "genBinaryAnd emits short-circuit AND instruction pattern" {
    var tree = Tree.init(testing.allocator);
    defer tree.deinit();

    try tree.appendExpr(1, .{ .Int = 1 });
    try tree.appendExpr(2, .{ .Int = 0 });

    var t = Tacky.init(testing.allocator, tree);
    defer t.deinit();

    const result = try t.genBinaryAnd(.{
        .operator = .And,
        .left = 1,
        .right = 2,
    });

    switch (result) {
        .Var => |v| try testing.expectEqualStrings("tmp.3", v.name),
        else => return error.ExpectedResultVar,
    }

    try testing.expectEqual(@as(usize, 9), t.instructions.items.len);

    switch (t.instructions.items[0]) {
        .Copy => {},
        else => return error.ExpectedCopy1,
    }

    switch (t.instructions.items[1]) {
        .JumpIfZero => {},
        else => return error.ExpectedJumpIfZero1,
    }

    switch (t.instructions.items[2]) {
        .Copy => {},
        else => return error.ExpectedCopy2,
    }

    switch (t.instructions.items[3]) {
        .JumpIfZero => {},
        else => return error.ExpectedJumpIfZero2,
    }

    switch (t.instructions.items[4]) {
        .Copy => |c| switch (c.src) {
            .Constant => |n| try testing.expectEqual(@as(i64, 1), n),
            else => return error.ExpectedTrueConstant,
        },
        else => return error.ExpectedCopyTrue,
    }

    switch (t.instructions.items[5]) {
        .Jump => {},
        else => return error.ExpectedJump,
    }

    switch (t.instructions.items[6]) {
        .Label => |l| try testing.expect(std.mem.startsWith(u8, l.identifier, "false_Label_")),
        else => return error.ExpectedFalseLabel,
    }

    switch (t.instructions.items[7]) {
        .Copy => |c| switch (c.src) {
            .Constant => |n| try testing.expectEqual(@as(i64, 0), n),
            else => return error.ExpectedFalseConstant,
        },
        else => return error.ExpectedCopyFalse,
    }
}

test "genBinaryOr emits short-circuit OR instruction pattern" {
    var tree = Tree.init(testing.allocator);
    defer tree.deinit();

    try tree.appendExpr(1, .{ .Int = 0 });
    try tree.appendExpr(2, .{ .Int = 1 });

    var t = Tacky.init(testing.allocator, tree);
    defer t.deinit();

    const result = try t.genBinaryOr(.{
        .operator = .Or,
        .left = 1,
        .right = 2,
    });

    switch (result) {
        .Var => |v| try testing.expectEqualStrings("tmp.3", v.name),
        else => return error.ExpectedResultVar,
    }

    try testing.expectEqual(@as(usize, 9), t.instructions.items.len);

    switch (t.instructions.items[1]) {
        .JumpIfNotZero => {},
        else => return error.ExpectedJumpIfNotZero1,
    }

    switch (t.instructions.items[3]) {
        .JumpIfNotZero => {},
        else => return error.ExpectedJumpIfNotZero2,
    }

    switch (t.instructions.items[4]) {
        .Copy => |c| switch (c.src) {
            .Constant => |n| try testing.expectEqual(@as(i64, 0), n),
            else => return error.ExpectedFalseConstant,
        },
        else => return error.ExpectedCopyFalse,
    }

    switch (t.instructions.items[6]) {
        .Label => |l| try testing.expect(std.mem.startsWith(u8, l.identifier, "true_Label_")),
        else => return error.ExpectedTrueLabel,
    }

    switch (t.instructions.items[7]) {
        .Copy => |c| switch (c.src) {
            .Constant => |n| try testing.expectEqual(@as(i64, 1), n),
            else => return error.ExpectedTrueConstant,
        },
        else => return error.ExpectedCopyTrue,
    }
}
