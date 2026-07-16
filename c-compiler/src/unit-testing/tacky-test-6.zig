// Ch8 loop tests updated for the Ch9 AST/TACKY API.
const std = @import("std");

const CompilerCore = @import("compiler-core");
const tacky_mod = CompilerCore.tacky;
const trees = CompilerCore.ast;
const temps = CompilerCore.tempRegistries;

const Tacky = tacky_mod.Tacky;
const TackyInstr = tacky_mod.TackyInstr;

const Tree = trees.Tree;
const Statement = trees.Statement;
const ExprId = trees.ExprId;
const StatementId = trees.StatementId;

const TempVarRegistry = temps.TempVarRegistry;

fn makeTree(allocator: std.mem.Allocator) Tree {
    return Tree.init(allocator);
}

fn countInstr(t: *Tacky, comptime tag: std.meta.Tag(TackyInstr)) usize {
    var count: usize = 0;

    for (t.instructions.items) |instruction| {
        if (std.meta.activeTag(instruction) == tag) {
            count += 1;
        }
    }

    return count;
}

test "tacky while emits continue label condition body jump break label" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = makeTree(arena.allocator());

    const condition_id: ExprId = 1;
    const body_id: StatementId = 2;

    try tree.appendExpr(condition_id, .{ .Int = 1 });
    try tree.appendStmnt(body_id, .{
        .Break = .{ .labelIdentifier = "while.0" },
    });

    var tacky = Tacky.init(&arena, tree, &registry);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .While = .{
            .labelIdentifier = "while.0",
            .condition = condition_id,
            .body = body_id,
        },
    });

    try std.testing.expectEqual(
        @as(usize, 2),
        countInstr(&tacky, .Label),
    );
    try std.testing.expectEqual(
        @as(usize, 1),
        countInstr(&tacky, .JumpIfZero),
    );
    try std.testing.expectEqual(
        @as(usize, 2),
        countInstr(&tacky, .Jump),
    );
}

test "tacky do while emits start body continue condition jump break" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = makeTree(arena.allocator());

    const condition_id: ExprId = 1;
    const body_id: StatementId = 2;

    try tree.appendExpr(condition_id, .{ .Int = 1 });
    try tree.appendStmnt(body_id, .{
        .Continue = .{ .labelIdentifier = "dowhile.0" },
    });

    var tacky = Tacky.init(&arena, tree, &registry);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .DoWhile = .{
            .labelIdentifier = "dowhile.0",
            .condition = condition_id,
            .body = body_id,
        },
    });

    try std.testing.expectEqual(
        @as(usize, 3),
        countInstr(&tacky, .Label),
    );
    try std.testing.expectEqual(
        @as(usize, 1),
        countInstr(&tacky, .JumpIfNotZero),
    );
    try std.testing.expectEqual(
        @as(usize, 1),
        countInstr(&tacky, .Jump),
    );
}

test "tacky for empty condition emits infinite loop shape" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = makeTree(arena.allocator());

    const body_id: StatementId = 1;
    try tree.appendStmnt(body_id, Statement.Null);

    var tacky = Tacky.init(&arena, tree, &registry);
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

    try std.testing.expectEqual(
        @as(usize, 3),
        countInstr(&tacky, .Label),
    );
    try std.testing.expectEqual(
        @as(usize, 0),
        countInstr(&tacky, .JumpIfZero),
    );
    try std.testing.expectEqual(
        @as(usize, 1),
        countInstr(&tacky, .Jump),
    );
}

test "tacky for with condition and post emits condition check and post expression" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = makeTree(arena.allocator());

    const condition_id: ExprId = 1;
    const post_id: ExprId = 2;
    const body_id: StatementId = 3;

    try tree.appendExpr(condition_id, .{ .Int = 1 });
    try tree.appendExpr(post_id, .{ .Int = 99 });
    try tree.appendStmnt(body_id, Statement.Null);

    var tacky = Tacky.init(&arena, tree, &registry);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .For = .{
            .labelIdentifier = "for.0",
            .init = .{ .InitExpr = .{ .expr = null } },
            .condition = condition_id,
            .exp = post_id,
            .body = body_id,
        },
    });

    try std.testing.expectEqual(
        @as(usize, 3),
        countInstr(&tacky, .Label),
    );
    try std.testing.expectEqual(
        @as(usize, 1),
        countInstr(&tacky, .JumpIfZero),
    );
    try std.testing.expectEqual(
        @as(usize, 1),
        countInstr(&tacky, .Jump),
    );
}

test "tacky break emits jump to break label" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    const tree = makeTree(arena.allocator());

    var tacky = Tacky.init(&arena, tree, &registry);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .Break = .{ .labelIdentifier = "while.0" },
    });

    try std.testing.expectEqual(
        @as(usize, 1),
        tacky.instructions.items.len,
    );

    switch (tacky.instructions.items[0]) {
        .Jump => |jump| {
            try std.testing.expect(
                std.mem.indexOf(u8, jump.target, "break") != null,
            );
        },
        else => return error.ExpectedJump,
    }
}

test "tacky continue emits jump to continue label" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    const tree = makeTree(arena.allocator());

    var tacky = Tacky.init(&arena, tree, &registry);
    defer tacky.deinit();

    try tacky.statementToTackyInstrs(.{
        .Continue = .{ .labelIdentifier = "for.0" },
    });

    try std.testing.expectEqual(
        @as(usize, 1),
        tacky.instructions.items.len,
    );

    switch (tacky.instructions.items[0]) {
        .Jump => |jump| {
            try std.testing.expect(
                std.mem.indexOf(u8, jump.target, "continue") != null,
            );
        },
        else => return error.ExpectedJump,
    }
}

test "tacky for init declaration emits copy" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = makeTree(arena.allocator());

    const initializer_id: ExprId = 1;
    try tree.appendExpr(initializer_id, .{ .Int = 10 });

    var tacky = Tacky.init(&arena, tree, &registry);
    defer tacky.deinit();

    try tacky.forInitToInstrs(.{
        .Declaration = .{
            .decl = .{
                .identifier = "i.0",
                .init = initializer_id,
            },
        },
    });

    try std.testing.expectEqual(
        @as(usize, 1),
        tacky.instructions.items.len,
    );

    switch (tacky.instructions.items[0]) {
        .Copy => |copy| {
            switch (copy.src) {
                .Constant => |value| {
                    try std.testing.expectEqual(
                        @as(i64, 10),
                        value,
                    );
                },
                else => return error.ExpectedConstant,
            }

            switch (copy.dst) {
                .Var => |variable| {
                    try std.testing.expectEqualStrings(
                        "i.0",
                        variable.name,
                    );
                },
                else => return error.ExpectedVar,
            }
        },
        else => return error.ExpectedCopy,
    }
}
