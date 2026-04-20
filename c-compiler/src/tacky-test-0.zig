const std = @import("std");
const testing = std.testing;

const tacky_mod = @import("./tacky.zig");
const ast_mod = @import("./ast.zig");

const Tacky = tacky_mod.Tacky;
const TackyVal = tacky_mod.TackyVal;
const TackyInstr = tacky_mod.TackyInstr;
const TackyUnaryOperator = tacky_mod.TackyUnaryOperator;
const TempVarRegistry = tacky_mod.TempVarRegistry;

const Tree = ast_mod.Tree;
const Function = ast_mod.Function;
const Statement = ast_mod.Statement;
const ReturnStatement = ast_mod.ReturnStatement;
const Expr = ast_mod.Expr;
const UnaryOperand = ast_mod.UnaryOperand;
const UnaryOp = ast_mod.UnaryOperator;

fn makeIntReturnTree(allocator: std.mem.Allocator, fun_name: []const u8, value: i64) Tree {
    var tree = Tree.init(allocator);

    tree.rootFun = .{
        .name = fun_name,
        .body = .{
            .Return = .{
                .returnValue = .{ .Int = value },
            },
        },
    };

    return tree;
}

fn makeUnaryReturnTree(
    allocator: std.mem.Allocator,
    fun_name: []const u8,
    op: UnaryOp,
    value: i64,
) !Tree {
    var tree = Tree.init(allocator);

    const inner = try allocator.create(Expr);
    inner.* = .{ .Int = value };

    tree.rootFun = .{
        .name = fun_name,
        .body = .{
            .Return = .{
                .returnValue = .{
                    .UnaryOp = .{
                        .operator = op,
                        .expr = inner,
                    },
                },
            },
        },
    };

    return tree;
}

test "TempVarRegistry generates sequential names" {
    var reg = TempVarRegistry{};

    const n1 = try reg.getTempVarName(testing.allocator);
    defer testing.allocator.free(n1);

    const n2 = try reg.getTempVarName(testing.allocator);
    defer testing.allocator.free(n2);

    const n3 = try reg.getTempVarName(testing.allocator);
    defer testing.allocator.free(n3);

    try testing.expectEqualStrings("tmp.1", n1);
    try testing.expectEqualStrings("tmp.2", n2);
    try testing.expectEqualStrings("tmp.3", n3);
}

test "convertUnaryOperator maps complement" {
    var tree = makeIntReturnTree(testing.allocator, "main", 1);
    defer tree.deinit();

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    const op = try tacky.convertUnaryOperator(ast_mod.UnaryOperator.COMPLEMENT);
    try testing.expectEqual(TackyUnaryOperator.COMPLEMENT, op);
}

test "convertUnaryOperator maps negate" {
    var tree = makeIntReturnTree(testing.allocator, "main", 1);
    defer tree.deinit();

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    const op = try tacky.convertUnaryOperator(ast_mod.UnaryOperator.NEGATE);
    try testing.expectEqual(TackyUnaryOperator.NEGATE, op);
}

test "convertUnaryOperator rejects decrement" {
    var tree = makeIntReturnTree(testing.allocator, "main", 1);
    defer tree.deinit();

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    try testing.expectError(
        error.TackyErrorNoDecrementOperatorSupported,
        tacky.convertUnaryOperator(ast_mod.UnaryOperator.DECREMENT),
    );
}

test "exprToTackyInstrs int returns constant and emits no instructions" {
    var tree = makeIntReturnTree(testing.allocator, "main", 123);
    defer tree.deinit();

    var tacky = Tacky.init(testing.allocator, tree);
    defer tacky.deinit();

    const val = try tacky.exprToTackyInstrs(.{ .Int = 123 });

    switch (val) {
        .Constant => |n| try testing.expectEqual(@as(i64, 123), n),
        else => return error.ExpectedConstantTackyVal,
    }

    try testing.expectEqual(@as(usize, 0), tacky.instructions.items.len);
}

test "exprToTackyInstrs unary negate emits unary instruction and returns temp var" {
    var tree = try makeUnaryReturnTree(testing.allocator, "main", UnaryOp.NEGATE, 7);
    defer {
        const inner = tree.rootFun.body.Return.returnValue.UnaryOp.expr;
        testing.allocator.destroy(inner);
        tree.deinit();
    }

    var tacky = Tacky.init(testing.allocator, tree);
    defer {
        for (tacky.instructions.items) |instr| {
            switch (instr) {
                .Unary => |u| switch (u.dst) {
                    .Var => |v| testing.allocator.free(v.name),
                    else => {},
                },
                else => {},
            }
        }
        tacky.deinit();
    }

    const expr = tree.rootFun.body.Return.returnValue;
    const out = try tacky.exprToTackyInstrs(expr);

    switch (out) {
        .Var => |v| try testing.expectEqualStrings("tmp.1", v.name),
        else => return error.ExpectedTempVarResult,
    }

    try testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Unary => |u| {
            try testing.expectEqual(TackyUnaryOperator.NEGATE, u.operator);

            switch (u.src) {
                .Constant => |n| try testing.expectEqual(@as(i64, 7), n),
                else => return error.ExpectedConstantSource,
            }

            switch (u.dst) {
                .Var => |v| try testing.expectEqualStrings("tmp.1", v.name),
                else => return error.ExpectedVarDest,
            }
        },
        else => return error.ExpectedUnaryInstruction,
    }
}

test "exprToTackyInstrs unary complement emits complement instruction" {
    var tree = try makeUnaryReturnTree(testing.allocator, "main", ast_mod.UnaryOperator.COMPLEMENT, 5);
    defer {
        const inner = tree.rootFun.body.Return.returnValue.UnaryOp.expr;
        testing.allocator.destroy(inner);
        tree.deinit();
    }

    var tacky = Tacky.init(testing.allocator, tree);
    defer {
        for (tacky.instructions.items) |instr| {
            switch (instr) {
                .Unary => |u| switch (u.dst) {
                    .Var => |v| testing.allocator.free(v.name),
                    else => {},
                },
                else => {},
            }
        }
        tacky.deinit();
    }

    _ = try tacky.exprToTackyInstrs(tree.rootFun.body.Return.returnValue);

    try testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Unary => |u| try testing.expectEqual(TackyUnaryOperator.COMPLEMENT, u.operator),
        else => return error.ExpectedUnaryInstruction,
    }
}

test "convertToTacky lowers return int into one Return instruction" {
    var tree = makeIntReturnTree(testing.allocator, "main", 88);
    defer tree.deinit();

    var tacky = Tacky.init(testing.allocator, tree);
    defer {
        if (tacky.tackyProgramOutput) |program| {
            testing.allocator.free(program.function.body);
        }
        tacky.deinit();
    }

    try tacky.convertToTacky();

    try testing.expect(tacky.tackyProgramOutput != null);

    const program = tacky.tackyProgramOutput.?;
    try testing.expectEqualStrings("main", program.function.identifier);
    try testing.expectEqual(@as(usize, 1), program.function.body.len);

    switch (program.function.body[0]) {
        .Return => |ret| {
            switch (ret.val) {
                .Constant => |n| try testing.expectEqual(@as(i64, 88), n),
                else => return error.ExpectedConstantReturn,
            }
        },
        else => return error.ExpectedReturnInstruction,
    }
}

test "convertToTacky lowers return unary negate into Unary then Return" {
    var tree = try makeUnaryReturnTree(testing.allocator, "main", UnaryOp.NEGATE, 3);
    defer {
        const inner = tree.rootFun.body.Return.returnValue.UnaryOp.expr;
        testing.allocator.destroy(inner);
        tree.deinit();
    }

    var tacky = Tacky.init(testing.allocator, tree);
    defer {
        if (tacky.tackyProgramOutput) |program| {
            for (program.function.body) |instr| {
                switch (instr) {
                    .Unary => |u| switch (u.dst) {
                        .Var => |v| testing.allocator.free(v.name),
                        else => {},
                    },
                    .Return => |r| switch (r.val) {
                        .Var => |v| {
                            _ = v;
                        }, // same name owned elsewhere in this design
                        else => {},
                    },
                }
            }
            testing.allocator.free(program.function.body);
        }
        tacky.deinit();
    }

    try tacky.convertToTacky();

    const program = tacky.tackyProgramOutput.?;
    try testing.expectEqual(@as(usize, 2), program.function.body.len);

    switch (program.function.body[0]) {
        .Unary => |u| {
            try testing.expectEqual(TackyUnaryOperator.NEGATE, u.operator);

            switch (u.src) {
                .Constant => |n| try testing.expectEqual(@as(i64, 3), n),
                else => return error.ExpectedConstantSource,
            }

            switch (u.dst) {
                .Var => |v| try testing.expectEqualStrings("tmp.1", v.name),
                else => return error.ExpectedTempDst,
            }
        },
        else => return error.ExpectedUnaryInstruction,
    }

    switch (program.function.body[1]) {
        .Return => |r| {
            switch (r.val) {
                .Var => |v| try testing.expectEqualStrings("tmp.1", v.name),
                else => return error.ExpectedVarReturn,
            }
        },
        else => return error.ExpectedReturnInstruction,
    }
}
