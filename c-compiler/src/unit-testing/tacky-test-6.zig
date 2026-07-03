// ch8 loops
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

fn makeTree(allocator: std.mem.Allocator) Tree {
    var tree = Tree.init(allocator);
    tree.rootFun = .{
        .name = "main",
        .body = .{ .items = &[_]BlockItem{} },
    };
    return tree;
}

fn countInstr(t: *Tacky, comptime tag: std.meta.Tag(TackyInstr)) usize {
    var n: usize = 0;
    for (t.instructions.items) |instr| {
        if (instr == tag) n += 1;
    }
    return n;
}

test "tacky while emits continue label condition body jump break label" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = makeTree(arena.allocator());

    const cond_id: ExprId = 1;
    const body_id: StatementId = 2;

    try tree.appendExpr(cond_id, .{ .Int = 1 });
    try tree.appendStmnt(body_id, .{ .Break = .{ .labelIdentifier = "while.0" } });

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .While = .{
            .labelIdentifier = "while.0",
            .condition = cond_id,
            .body = body_id,
        },
    });

    try std.testing.expectEqual(@as(usize, 2), countInstr(&tacky, .Label));
    try std.testing.expectEqual(@as(usize, 1), countInstr(&tacky, .JumpIfZero));
    try std.testing.expectEqual(@as(usize, 2), countInstr(&tacky, .Jump)); // body break + loop back jump
}

test "tacky do while emits start body continue condition jump break" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = makeTree(arena.allocator());

    const cond_id: ExprId = 1;
    const body_id: StatementId = 2;

    try tree.appendExpr(cond_id, .{ .Int = 1 });
    try tree.appendStmnt(body_id, .{ .Continue = .{ .labelIdentifier = "dowhile.0" } });

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .DoWhile = .{
            .labelIdentifier = "dowhile.0",
            .condition = cond_id,
            .body = body_id,
        },
    });

    try std.testing.expectEqual(@as(usize, 3), countInstr(&tacky, .Label));
    try std.testing.expectEqual(@as(usize, 1), countInstr(&tacky, .JumpIfNotZero));
    try std.testing.expectEqual(@as(usize, 1), countInstr(&tacky, .Jump)); // continue jump
}

test "tacky for empty condition emits infinite loop shape" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = makeTree(arena.allocator());

    const body_id: StatementId = 1;
    try tree.appendStmnt(body_id, Statement.Null);

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .For = .{
            .labelIdentifier = "for.0",
            .init = .{ .InitExpr = .{ .expr = null } },
            .condition = null,
            .exp = null,
            .body = body_id,
        },
    });

    try std.testing.expectEqual(@as(usize, 3), countInstr(&tacky, .Label)); // start, continue, break
    try std.testing.expectEqual(@as(usize, 0), countInstr(&tacky, .JumpIfZero));
    try std.testing.expectEqual(@as(usize, 1), countInstr(&tacky, .Jump)); // back to start
}

test "tacky for with condition and post emits condition check and post expression" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = makeTree(arena.allocator());

    const cond_id: ExprId = 1;
    const post_id: ExprId = 2;
    const body_id: StatementId = 3;

    try tree.appendExpr(cond_id, .{ .Int = 1 });
    try tree.appendExpr(post_id, .{ .Int = 99 });
    try tree.appendStmnt(body_id, Statement.Null);

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .For = .{
            .labelIdentifier = "for.0",
            .init = .{ .InitExpr = .{ .expr = null } },
            .condition = cond_id,
            .exp = post_id,
            .body = body_id,
        },
    });

    try std.testing.expectEqual(@as(usize, 3), countInstr(&tacky, .Label));
    try std.testing.expectEqual(@as(usize, 1), countInstr(&tacky, .JumpIfZero));
    try std.testing.expectEqual(@as(usize, 1), countInstr(&tacky, .Jump));
}

test "tacky break emits jump to break label" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    const tree = makeTree(arena.allocator());

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .Break = .{ .labelIdentifier = "while.0" },
    });

    try std.testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Jump => |j| try std.testing.expect(std.mem.indexOf(u8, j.target, "break") != null),
        else => return error.ExpectedJump,
    }
}

test "tacky continue emits jump to continue label" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    const tree = makeTree(arena.allocator());

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .Continue = .{ .labelIdentifier = "for.0" },
    });

    try std.testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Jump => |j| try std.testing.expect(std.mem.indexOf(u8, j.target, "continue") != null),
        else => return error.ExpectedJump,
    }
}

test "tacky for init declaration emits copy" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var reg = TempVarRegistry{};
    var tree = makeTree(arena.allocator());

    const init_id: ExprId = 1;
    try tree.appendExpr(init_id, .{ .Int = 10 });

    var tacky = Tacky.init(&arena, tree, &reg);
    defer tacky.deinit();

    try tacky.forInitToInstrs(.{
        .Declaration = .{ .decl = .{
            .identifier = "i.0",
            .init = init_id,
        } },
    });

    try std.testing.expectEqual(@as(usize, 1), tacky.instructions.items.len);

    switch (tacky.instructions.items[0]) {
        .Copy => |copy| {
            switch (copy.src) {
                .Constant => |v| try std.testing.expectEqual(@as(i64, 10), v),
                else => return error.ExpectedConstant,
            }

            switch (copy.dst) {
                .Var => |v| try std.testing.expectEqualStrings("i.0", v.name),
                else => return error.ExpectedVar,
            }
        },
        else => return error.ExpectedCopy,
    }
}
