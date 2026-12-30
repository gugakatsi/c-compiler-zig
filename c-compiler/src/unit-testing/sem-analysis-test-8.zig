// Chapter 10: static storage duration, linkage, and Chapter 9 regressions.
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
    try tree.appendDeclaration(.{ .FuncDecl = .{
        .identifier = name,
        .params = params,
        .body = if (body_items) |items| try block(allocator, items) else null,
    } });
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

    const body_items = sa.transformedAst.declarations.items[0].FuncDecl.body.?.items;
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

    const function = sa.transformedAst.declarations.items[0].FuncDecl;
    try testing.expectEqual(@as(usize, 1), function.params.len);
    try testing.expect(!std.mem.eql(u8, function.params[0].identifier, "value"));

    switch (function.body.?.items[0]) {
        .statement => |statement| switch (statement) {
            .Return => |ret| switch (ret.returnValue) {
                .Var => |ref| try testing.expectEqualStrings(
                    function.params[0].identifier,
                    ref.identifier,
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

    const input = tree.declarations.items[1].FuncDecl.body.?.items[0].statement.Return.returnValue.FunctionCall.args.?;
    const output = mainItems(&sa)[0].statement.Return.returnValue.FunctionCall.args.?;
    try testing.expectEqualSlices(ExprId, input, output);
    try testing.expect(input.ptr != output.ptr);
    const symbol = sa.symTable.getSym("add") orelse return error.ExpectedAddSymbol;
    switch (symbol.typeT) {
        .Function => |function_type| {
            try testing.expectEqual(@as(usize, 2), function_type.paramCount);
            try testing.expect(!symbol.attr.FunAttr.defined);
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
        .Function => try testing.expect(symbol.attr.FunAttr.defined),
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

// Each case owns an arena. The input and transformed trees stay alive through
// the assertions. Expression IDs 1 and 2 are literals; 3 reads the variable y.
const Scenario = struct {
    arena: std.heap.ArenaAllocator = std.heap.ArenaAllocator.init(testing.allocator),
    registry: TempVarRegistry = .{},

    fn analyze(self: *Scenario, globals: []const Declaration, locals: ?[]const BlockItem) !SemanticAnalysis {
        const a = self.arena.allocator();
        var tree = Tree.init(a);
        try tree.appendExpr(1, .{ .Int = 42 });
        try tree.appendExpr(2, .{ .Int = 7 });
        try tree.appendExpr(3, .{ .Var = .{ .identifier = "y" } });
        for (globals) |decl| try tree.appendDeclaration(decl);
        if (locals) |items| try appendFunction(&tree, a, "main", try emptyParams(a), items);
        var sa = makeSa(&self.arena, tree, &self.registry);
        try resolveAll(&sa);
        return sa;
    }
};

fn variable(name: []const u8, sc: ?trees.StorageClass, id: ?ExprId) Declaration {
    return .{ .VarDecl = .{ .identifier = name, .storageClass = sc, .init = id } };
}

fn local(name: []const u8, sc: ?trees.StorageClass, id: ?ExprId) BlockItem {
    return .{ .declaration = variable(name, sc, id) };
}

fn functionDecl(sc: ?trees.StorageClass, defined: bool) Declaration {
    return .{ .FuncDecl = .{
        .identifier = "f",
        .storageClass = sc,
        .params = &.{},
        .body = if (defined) .{ .items = &.{} } else null,
    } };
}

fn expectStatic(sa: *SemanticAnalysis, name: []const u8, global: bool, initial: sem.InitialValue) !void {
    const sym = sa.symTable.getSym(name) orelse return error.MissingSymbol;
    try testing.expect(sym.typeT == .Int);
    try testing.expect(sym.attr == .StaticAttr);
    try testing.expectEqual(global, sym.attr.StaticAttr.global);
    try testing.expectEqualDeep(initial, sym.attr.StaticAttr.initialValue);
}

test "for initializer rejects static and extern storage classes" {
    for ([_]trees.StorageClass{ .STATIC, .EXTERN }) |sc| {
        var ctx = Scenario{};
        defer ctx.arena.deinit();
        const a = ctx.arena.allocator();
        var tree = Tree.init(a);
        try tree.appendStmnt(1, Statement.Null);
        try appendFunction(&tree, a, "main", try emptyParams(a), &.{.{ .statement = .{ .For = .{
            .labelIdentifier = "",
            .init = .{ .Declaration = .{ .decl = .{ .identifier = "i", .storageClass = sc } } },
            .body = 1,
        } } }});
        var sa = makeSa(&ctx.arena, tree, &ctx.registry);
        defer sa.deinit() catch unreachable;
        try sa.resolve();
        try sa.resolveStatementLabels();
        try testing.expectError(error.StorageClassInForInit, sa.typeCheck());
    }
}

fn mainItems(sa: *SemanticAnalysis) []const BlockItem {
    const decls = sa.transformedAst.declarations.items;
    return decls[decls.len - 1].FuncDecl.body.?.items;
}

test "file scope int is tentative" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{variable("x", null, null)}, null);
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", true, .Tentative);
}

test "static int has internal linkage and tentative storage" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{variable("x", .STATIC, null)}, null);
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", false, .Tentative);
}

test "extern alone does not define storage" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{variable("x", .EXTERN, null)}, null);
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", true, .NoInitializer);
}

test "extern with initializer defines storage" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{variable("x", .EXTERN, 1)}, null);
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", true, .{ .Initial = 42 });
}

test "extern then tentative becomes tentative" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{ variable("x", .EXTERN, null), variable("x", null, null) }, null);
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", true, .Tentative);
}

test "repeated tentative and extern preserve tentative" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{ variable("x", null, null), variable("x", null, null), variable("x", .EXTERN, null) }, null);
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", true, .Tentative);
}

test "tentative followed by definition uses the initializer" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{ variable("x", null, null), variable("x", null, 1) }, null);
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", true, .{ .Initial = 42 });
}

test "definition survives tentative and extern declarations" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{ variable("x", null, 1), variable("x", null, null), variable("x", .EXTERN, null) }, null);
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", true, .{ .Initial = 42 });
}

test "extern inherits internal linkage and initializer" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{ variable("x", .STATIC, 1), variable("x", .EXTERN, null) }, null);
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", false, .{ .Initial = 42 });
}

test "extern definition completes a static tentative definition" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{ variable("x", .STATIC, null), variable("x", .EXTERN, 1) }, null);
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", false, .{ .Initial = 42 });
}

test "two initialized definitions conflict" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.ConflictingFileScopeDefinitions, ctx.analyze(&.{ variable("x", null, 1), variable("x", null, 2) }, null));
}

test "extern initializer cannot redefine an object" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.ConflictingFileScopeDefinitions, ctx.analyze(&.{ variable("x", null, 1), variable("x", .EXTERN, 1) }, null));
}

test "static after extern conflicts" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.SemAnalysisErrorConflictingVariableLinkage, ctx.analyze(&.{ variable("x", .EXTERN, null), variable("x", .STATIC, null) }, null));
}

test "ordinary file variable after static conflicts" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.SemAnalysisErrorConflictingVariableLinkage, ctx.analyze(&.{ variable("x", .STATIC, null), variable("x", null, null) }, null));
}

test "file initializer cannot read another variable" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.NonConstantInitializer, ctx.analyze(&.{ variable("y", null, null), variable("x", null, 3) }, null));
}

test "function redeclared as object" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.FuncRedeclaredAsVariable, ctx.analyze(&.{ functionDecl(null, false), variable("f", null, null) }, null));
}

test "object redeclared as function" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.IncompatibleFunctionDeclarations, ctx.analyze(&.{ variable("f", null, null), functionDecl(null, false) }, null));
}

test "static function after external prototype" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.StaticFunctionFollowsNonStatic, ctx.analyze(&.{ functionDecl(null, false), functionDecl(.STATIC, false) }, null));
}

test "plain definition inherits static prototype linkage" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{ functionDecl(.STATIC, false), functionDecl(null, true) }, null);
    defer sa.deinit() catch unreachable;
    const sym = sa.symTable.getSym("f") orelse return error.MissingFunction;
    try testing.expect(sym.attr == .FunAttr);
    try testing.expect(sym.attr.FunAttr.defined);
    try testing.expect(!sym.attr.FunAttr.global);
}

test "extern prototype preserves static function definition" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{ functionDecl(.STATIC, true), functionDecl(.EXTERN, false) }, null);
    defer sa.deinit() catch unreachable;
    const sym = sa.symTable.getSym("f") orelse return error.MissingFunction;
    try testing.expect(sym.attr == .FunAttr);
    try testing.expect(sym.attr.FunAttr.defined);
    try testing.expect(!sym.attr.FunAttr.global);
}

test "block extern introduces an external name" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{}, &.{local("x", .EXTERN, null)});
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", true, .NoInitializer);
    try testing.expectEqualStrings("x", mainItems(&sa)[0].declaration.VarDecl.identifier);
}

test "repeated block extern preserves internal definition" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{variable("x", .STATIC, 1)}, &.{ local("x", .EXTERN, null), local("x", .EXTERN, null) });
    defer sa.deinit() catch unreachable;
    try expectStatic(&sa, "x", false, .{ .Initial = 42 });
    try testing.expectEqualStrings("x", mainItems(&sa)[0].declaration.VarDecl.identifier);
}

test "block extern cannot have an initializer" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.InitializerOnLocalExternVarDeclaration, ctx.analyze(&.{}, &.{local("x", .EXTERN, 1)}));
}

test "block extern cannot redeclare a function as an object" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.FunctionRedeclaredAsVariable, ctx.analyze(&.{functionDecl(null, false)}, &.{local("f", .EXTERN, null)}));
}

test "automatic then extern in same scope conflicts" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.ConflictingLocalDeclarations, ctx.analyze(&.{}, &.{ local("x", null, null), local("x", .EXTERN, null) }));
}

test "extern then automatic in same scope conflicts" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.DuplicateVariableDeclaration, ctx.analyze(&.{}, &.{ local("x", .EXTERN, null), local("x", null, null) }));
}

test "static local cannot read another variable" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.NonConstantInitializerOnLocalVariable, ctx.analyze(&.{variable("y", null, null)}, &.{local("x", .STATIC, 3)}));
}

test "static block function prototype is rejected" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    try testing.expectError(error.StaticFunctionDeclarationInBlockScope, ctx.analyze(&.{}, &.{.{ .declaration = functionDecl(.STATIC, false) }}));
}

test "static local defaults to zero" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{}, &.{local("x", .STATIC, null)});
    defer sa.deinit() catch unreachable;
    const name = mainItems(&sa)[0].declaration.VarDecl.identifier;
    try testing.expect(!std.mem.eql(u8, "x", name));
    try expectStatic(&sa, name, false, .{ .Initial = 0 });
}

test "static local shadows file variable independently" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{variable("x", null, 1)}, &.{local("x", .STATIC, 2)});
    defer sa.deinit() catch unreachable;
    const name = mainItems(&sa)[0].declaration.VarDecl.identifier;
    try testing.expect(!std.mem.eql(u8, "x", name));
    try expectStatic(&sa, name, false, .{ .Initial = 7 });
    try expectStatic(&sa, "x", true, .{ .Initial = 42 });
}

test "automatic local accepts a runtime initializer" {
    var ctx = Scenario{};
    defer ctx.arena.deinit();
    var sa = try ctx.analyze(&.{variable("y", null, null)}, &.{local("x", null, 3)});
    defer sa.deinit() catch unreachable;
    const name = mainItems(&sa)[0].declaration.VarDecl.identifier;
    try testing.expect(!std.mem.eql(u8, "x", name));
    try testing.expect(sa.symTable.getSym(name).?.attr == .LocalAttr);
}
