// Ch9 Functions
// Chapter 9: semantic analysis for functions, calls, and loops.
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");
const trees = CompilerCore.ast;
const sem = CompilerCore.semAnalysis;
const temps = CompilerCore.tempRegistries;

const Tree = trees.Tree;
const Block = trees.Block;
const BlockItem = trees.BlockItem;
const Statement = trees.Statement;
const Declaration = trees.Declaration;
const FunctionParam = trees.FunctionParam;
const ExprId = trees.ExprId;
const StatementId = trees.StatementId;
const BlockId = trees.BlockId;
const SemanticAnalysis = sem.SemanticAnalysis;
const TempVarRegistry = temps.TempVarRegistry;

fn makeSa(
    arena: *std.heap.ArenaAllocator,
    tree: Tree,
    registry: *TempVarRegistry,
) SemanticAnalysis {
    return SemanticAnalysis.init(arena, tree, registry);
}

fn emptyParams(allocator: std.mem.Allocator) ![]FunctionParam {
    return allocator.dupe(FunctionParam, &.{});
}

fn intParams(
    allocator: std.mem.Allocator,
    names: []const []const u8,
) ![]FunctionParam {
    const result = try allocator.alloc(FunctionParam, names.len);
    for (names, 0..) |name, i| {
        result[i] = .{ .variableType = .Int, .identifier = name };
    }
    return result;
}

fn block(
    allocator: std.mem.Allocator,
    source: []const BlockItem,
) !Block {
    return .{ .items = try allocator.dupe(BlockItem, source) };
}

fn appendFunction(
    tree: *Tree,
    allocator: std.mem.Allocator,
    name: []const u8,
    params: []FunctionParam,
    body_items: ?[]const BlockItem,
) !void {
    try tree.appendFunction(.{
        .identifier = name,
        .params = params,
        .body = if (body_items) |items| try block(allocator, items) else null,
    });
}

fn resolveAll(sa: *SemanticAnalysis) !void {
    try sa.resolve();
    try sa.resolveStatementLabels();
    try sa.typeCheck();
}

test "break outside loop is rejected" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .Break = .{ .labelIdentifier = "" } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;

    try sa.resolve();
    try testing.expectError(
        error.BreakStatementOutsideOfLoop,
        sa.resolveStatementLabels(),
    );
}

test "continue outside loop is rejected" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .Continue = .{ .labelIdentifier = "" } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;

    try sa.resolve();
    try testing.expectError(
        error.ContinueStatementOutsideOfLoop,
        sa.resolveStatementLabels(),
    );
}

test "while labels break inside its body" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    const condition_id: ExprId = 1;
    const body_id: StatementId = 2;

    try tree.appendExpr(condition_id, .{ .Int = 1 });
    try tree.appendStmnt(body_id, .{ .Break = .{ .labelIdentifier = "" } });
    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .While = .{
            .labelIdentifier = "",
            .condition = condition_id,
            .body = body_id,
        } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try sa.resolve();
    try sa.resolveStatementLabels();

    switch (sa.transformedAst.getStmnt(body_id).?) {
        .Break => |statement| try testing.expect(
            std.mem.startsWith(u8, statement.labelIdentifier, "while"),
        ),
        else => return error.ExpectedLabeledBreak,
    }
}

test "while labels continue inside its body" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    const condition_id: ExprId = 1;
    const body_id: StatementId = 2;

    try tree.appendExpr(condition_id, .{ .Int = 1 });
    try tree.appendStmnt(body_id, .{ .Continue = .{ .labelIdentifier = "" } });
    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .While = .{
            .labelIdentifier = "",
            .condition = condition_id,
            .body = body_id,
        } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try sa.resolve();
    try sa.resolveStatementLabels();

    switch (sa.transformedAst.getStmnt(body_id).?) {
        .Continue => |statement| try testing.expect(
            std.mem.startsWith(u8, statement.labelIdentifier, "while"),
        ),
        else => return error.ExpectedLabeledContinue,
    }
}

test "break inside if inside while gets the while label" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    const loop_condition: ExprId = 1;
    const if_condition: ExprId = 2;
    const then_id: StatementId = 3;
    const loop_body_id: StatementId = 4;

    try tree.appendExpr(loop_condition, .{ .Int = 1 });
    try tree.appendExpr(if_condition, .{ .Int = 1 });
    try tree.appendStmnt(then_id, .{ .Break = .{ .labelIdentifier = "" } });
    try tree.appendStmnt(loop_body_id, .{ .If = .{
        .cond = if_condition,
        .thenStatement = then_id,
        .elseStatement = null,
    } });

    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .While = .{
            .labelIdentifier = "",
            .condition = loop_condition,
            .body = loop_body_id,
        } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try sa.resolve();
    try sa.resolveStatementLabels();

    switch (sa.transformedAst.getStmnt(then_id).?) {
        .Break => |statement| try testing.expect(
            std.mem.startsWith(u8, statement.labelIdentifier, "while"),
        ),
        else => return error.ExpectedLabeledBreak,
    }
}

test "break inside compound inside for gets the for label" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    const condition_id: ExprId = 1;
    const compound_block_id: BlockId = 2;
    const body_id: StatementId = 3;

    try tree.appendExpr(condition_id, .{ .Int = 1 });
    try tree.appendBlock(compound_block_id, try block(
        arena.allocator(),
        &.{.{ .statement = .{ .Break = .{ .labelIdentifier = "" } } }},
    ));
    try tree.appendStmnt(body_id, .{ .Compound = .{ .block = compound_block_id } });

    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .For = .{
            .labelIdentifier = "",
            .init = .{ .InitExpr = .{ .expr = null } },
            .condition = condition_id,
            .exp = null,
            .body = body_id,
        } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try sa.resolve();
    try sa.resolveStatementLabels();

    const labeled_block = sa.transformedAst.getBlock(compound_block_id).?;
    switch (labeled_block.items[0]) {
        .statement => |statement| switch (statement) {
            .Break => |break_statement| try testing.expect(
                std.mem.startsWith(u8, break_statement.labelIdentifier, "for"),
            ),
            else => return error.ExpectedLabeledBreak,
        },
        else => return error.ExpectedStatement,
    }
}

test "for init declaration is renamed" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    const body_id: StatementId = 1;
    try tree.appendStmnt(body_id, Statement.Null);

    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .For = .{
            .labelIdentifier = "",
            .init = .{ .Declaration = .{
                .decl = .{ .identifier = "i", .init = null },
            } },
            .condition = null,
            .exp = null,
            .body = body_id,
        } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try sa.resolve();

    const body_items = sa.transformedAst.funs.items[0].body.?.items;
    switch (body_items[0]) {
        .statement => |statement| switch (statement) {
            .For => |for_statement| switch (for_statement.init) {
                .Declaration => |initDecl| {
                    try testing.expect(!std.mem.eql(
                        u8,
                        initDecl.decl.identifier,
                        "i",
                    ));
                    try testing.expect(std.mem.startsWith(
                        u8,
                        initDecl.decl.identifier,
                        "i",
                    ));
                },
                else => return error.ExpectedDeclarationInitializer,
            },
            else => return error.ExpectedForStatement,
        },
        else => return error.ExpectedStatement,
    }
}

test "function parameters and references are renamed consistently" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    try appendFunction(
        &tree,
        arena.allocator(),
        "identity",
        try intParams(arena.allocator(), &.{"value"}),
        &.{.{ .statement = .{ .Return = .{
            .returnValue = .{ .Var = .{ .identifier = "value" } },
        } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try resolveAll(&sa);

    const function = sa.transformedAst.funs.items[0];
    try testing.expectEqual(@as(usize, 1), function.params.len);
    try testing.expect(!std.mem.eql(u8, function.params[0].identifier, "value"));

    switch (function.body.?.items[0]) {
        .statement => |statement| switch (statement) {
            .Return => |ret| switch (ret.returnValue) {
                .Var => |variable| try testing.expectEqualStrings(
                    function.params[0].identifier,
                    variable.identifier,
                ),
                else => return error.ExpectedVariable,
            },
            else => return error.ExpectedReturn,
        },
        else => return error.ExpectedStatement,
    }
}

test "declared function call with correct arguments passes" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    const first_arg: ExprId = 1;
    const second_arg: ExprId = 2;
    try tree.appendExpr(first_arg, .{ .Int = 10 });
    try tree.appendExpr(second_arg, .{ .Int = 20 });

    try appendFunction(
        &tree,
        arena.allocator(),
        "add",
        try intParams(arena.allocator(), &.{ "a", "b" }),
        null,
    );
    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .Return = .{
            .returnValue = .{ .FunctionCall = .{
                .identifier = "add",
                .args = try arena.allocator().dupe(ExprId, &.{ first_arg, second_arg }),
            } },
        } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try resolveAll(&sa);

    const symbol = sa.symTable.getSym("add") orelse return error.ExpectedAddSymbol;
    switch (symbol.typeT) {
        .Function => |function_type| {
            try testing.expectEqual(@as(usize, 2), function_type.paramCount);
            try testing.expect(!function_type.defined);
        },
        else => return error.ExpectedFunctionSymbol,
    }
}

test "call to undeclared function is rejected during resolution" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .Return = .{
            .returnValue = .{ .FunctionCall = .{
                .identifier = "missing",
                .args = null,
            } },
        } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try testing.expectError(error.UndeclaredFunctionCall, sa.resolve());
}

test "function call with wrong argument count is rejected" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    const only_arg: ExprId = 1;
    try tree.appendExpr(only_arg, .{ .Int = 10 });

    try appendFunction(
        &tree,
        arena.allocator(),
        "add",
        try intParams(arena.allocator(), &.{ "a", "b" }),
        null,
    );
    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .Return = .{
            .returnValue = .{ .FunctionCall = .{
                .identifier = "add",
                .args = try arena.allocator().dupe(ExprId, &.{only_arg}),
            } },
        } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try sa.resolve();
    try testing.expectError(
        error.FunctionCalledWithWrongNumberOfArgs,
        sa.typeCheck(),
    );
}

test "incompatible function declarations are rejected" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    try appendFunction(
        &tree,
        arena.allocator(),
        "work",
        try intParams(arena.allocator(), &.{"x"}),
        null,
    );
    try appendFunction(
        &tree,
        arena.allocator(),
        "work",
        try intParams(arena.allocator(), &.{ "x", "y" }),
        null,
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try sa.resolve();
    try testing.expectError(error.IncompatibleFunctionDeclarations, sa.typeCheck());
}

test "function cannot be defined twice" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    try appendFunction(
        &tree,
        arena.allocator(),
        "answer",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .Return = .{ .returnValue = .{ .Int = 1 } } } }},
    );
    try appendFunction(
        &tree,
        arena.allocator(),
        "answer",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .Return = .{ .returnValue = .{ .Int = 2 } } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try sa.resolve();
    try testing.expectError(error.FunctionDefinedMoreThanOnce, sa.typeCheck());
}

test "prototype followed by one definition passes" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    try appendFunction(
        &tree,
        arena.allocator(),
        "answer",
        try emptyParams(arena.allocator()),
        null,
    );
    try appendFunction(
        &tree,
        arena.allocator(),
        "answer",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .Return = .{ .returnValue = .{ .Int = 42 } } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try resolveAll(&sa);

    const symbol = sa.symTable.getSym("answer") orelse return error.ExpectedAnswerSymbol;
    switch (symbol.typeT) {
        .Function => |function_type| try testing.expect(function_type.defined),
        else => return error.ExpectedFunctionSymbol,
    }
}

test "variable used as function is rejected" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{
            .{ .declaration = .{ .VarDecl = .{ .identifier = "value", .init = null } } },
            .{ .statement = .{ .Return = .{
                .returnValue = .{ .FunctionCall = .{
                    .identifier = "value",
                    .args = null,
                } },
            } } },
        },
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try sa.resolve();
    try testing.expectError(error.VariableUsedAsFunction, sa.typeCheck());
}

test "function name used as variable is rejected" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    try appendFunction(
        &tree,
        arena.allocator(),
        "helper",
        try emptyParams(arena.allocator()),
        null,
    );
    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .statement = .{ .Return = .{
            .returnValue = .{ .Var = .{ .identifier = "helper" } },
        } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try sa.resolve();
    try testing.expectError(error.FunctionNameUsedAsVariable, sa.typeCheck());
}

test "local function definition is rejected" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    const local_params = try emptyParams(arena.allocator());
    const local_body = try block(
        arena.allocator(),
        &.{.{ .statement = .{ .Return = .{ .returnValue = .{ .Int = 0 } } } }},
    );

    try appendFunction(
        &tree,
        arena.allocator(),
        "main",
        try emptyParams(arena.allocator()),
        &.{.{ .declaration = .{ .FuncDecl = .{
            .identifier = "nested",
            .params = local_params,
            .body = local_body,
        } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try testing.expectError(error.ErrorLocalFuncDeclarationWithBody, sa.resolve());
}

test "duplicate parameter names are rejected" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    var registry = TempVarRegistry{};
    var tree = Tree.init(arena.allocator());
    try appendFunction(
        &tree,
        arena.allocator(),
        "bad",
        try intParams(arena.allocator(), &.{ "x", "x" }),
        &.{.{ .statement = .{ .Return = .{ .returnValue = .{ .Int = 0 } } } }},
    );

    var sa = makeSa(&arena, tree, &registry);
    defer sa.deinit() catch unreachable;
    try testing.expectError(error.DuplicateVariableDeclaration, sa.resolve());
}
