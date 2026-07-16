// ch9 Fun calls
// Ch9 functions
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");

const tacky_mod = CompilerCore.tacky;
const ast_mod = CompilerCore.ast;
const temps = CompilerCore.tempRegistries;

const Tacky = tacky_mod.Tacky;
const TackyInstr = tacky_mod.TackyInstr;
const TackyVal = tacky_mod.TackyVal;

const Tree = ast_mod.Tree;
const BlockItem = ast_mod.BlockItem;
const Declaration = ast_mod.Declaration;
const ExprId = ast_mod.ExprId;
const FunctionParam = ast_mod.FunctionParam;

const TempVarRegistry = temps.TempVarRegistry;

fn ownedParams(
    allocator: std.mem.Allocator,
    params: []const FunctionParam,
) ![]FunctionParam {
    return allocator.dupe(FunctionParam, params);
}

fn ownedItems(
    allocator: std.mem.Allocator,
    items: []const BlockItem,
) ![]BlockItem {
    return allocator.dupe(BlockItem, items);
}

test "tacky skips function prototypes" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const allocator = arena.allocator();

    var tree = Tree.init(allocator);

    const prototypeParams = try ownedParams(
        allocator,
        &[_]FunctionParam{
            .{
                .variableType = .Int,
                .identifier = "value",
            },
        },
    );

    try tree.appendFunction(.{
        .identifier = "helper",
        .params = prototypeParams,
        .body = null,
    });

    const mainParams = try ownedParams(
        allocator,
        &[_]FunctionParam{
            .{
                .variableType = .Void,
                .identifier = "",
            },
        },
    );

    const mainItems = try ownedItems(
        allocator,
        &[_]BlockItem{
            .{
                .statement = .{
                    .Return = .{
                        .returnValue = .{ .Int = 5 },
                    },
                },
            },
        },
    );

    try tree.appendFunction(.{
        .identifier = "main",
        .params = mainParams,
        .body = .{
            .items = mainItems,
        },
    });

    var registry = TempVarRegistry{};

    var tacky = Tacky.init(
        &arena,
        tree,
        &registry,
    );
    defer tacky.deinit();

    try tacky.convertToTacky();

    const program = tacky.tackyProgramOutput orelse
        return error.ExpectedTackyProgram;

    // The helper prototype must not generate a TACKY function.
    try testing.expectEqual(
        @as(usize, 1),
        program.functions.len,
    );

    const mainFunction = program.functions[0];

    try testing.expectEqualStrings(
        "main",
        mainFunction.identifier,
    );

    // The synthetic void parameter must be removed.
    try testing.expectEqual(
        @as(usize, 0),
        mainFunction.params.len,
    );

    // Explicit return plus generated fallback return.
    try testing.expectEqual(
        @as(usize, 2),
        mainFunction.body.len,
    );

    switch (mainFunction.body[0]) {
        .Return => |ret| {
            switch (ret.val) {
                .Constant => |value| {
                    try testing.expectEqual(
                        @as(i64, 5),
                        value,
                    );
                },
                else => return error.ExpectedConstantReturn,
            }
        },
        else => return error.ExpectedReturn,
    }

    switch (mainFunction.body[1]) {
        .Return => |ret| {
            switch (ret.val) {
                .Constant => |value| {
                    try testing.expectEqual(
                        @as(i64, 0),
                        value,
                    );
                },
                else => return error.ExpectedFallbackConstant,
            }
        },
        else => return error.ExpectedFallbackReturn,
    }
}

test "tacky function preserves integer parameters" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const allocator = arena.allocator();

    var tree = Tree.init(allocator);

    const params = try ownedParams(
        allocator,
        &[_]FunctionParam{
            .{
                .variableType = .Int,
                .identifier = "left.0",
            },
            .{
                .variableType = .Int,
                .identifier = "right.1",
            },
        },
    );

    const items = try ownedItems(
        allocator,
        &[_]BlockItem{},
    );

    try tree.appendFunction(.{
        .identifier = "add",
        .params = params,
        .body = .{
            .items = items,
        },
    });

    var registry = TempVarRegistry{};

    var tacky = Tacky.init(
        &arena,
        tree,
        &registry,
    );
    defer tacky.deinit();

    try tacky.convertToTacky();

    const program = tacky.tackyProgramOutput orelse
        return error.ExpectedTackyProgram;

    try testing.expectEqual(
        @as(usize, 1),
        program.functions.len,
    );

    const function = program.functions[0];

    try testing.expectEqualStrings(
        "add",
        function.identifier,
    );

    try testing.expectEqual(
        @as(usize, 2),
        function.params.len,
    );

    try testing.expectEqualStrings(
        "left.0",
        function.params[0].identifier,
    );

    try testing.expectEqualStrings(
        "right.1",
        function.params[1].identifier,
    );

    try testing.expect(
        function.params[0].variableType == .Int,
    );

    try testing.expect(
        function.params[1].variableType == .Int,
    );

    // Empty body still receives the fallback return.
    try testing.expectEqual(
        @as(usize, 1),
        function.body.len,
    );

    switch (function.body[0]) {
        .Return => |ret| {
            switch (ret.val) {
                .Constant => |value| {
                    try testing.expectEqual(
                        @as(i64, 0),
                        value,
                    );
                },
                else => return error.ExpectedConstant,
            }
        },
        else => return error.ExpectedFallbackReturn,
    }
}

test "tacky function call lowers arguments and result" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const allocator = arena.allocator();

    var tree = Tree.init(allocator);

    const firstId: ExprId = 1;
    const secondId: ExprId = 2;

    try tree.appendExpr(firstId, .{
        .Int = 10,
    });

    try tree.appendExpr(secondId, .{
        .Int = 20,
    });

    const argumentIds = try allocator.dupe(
        ExprId,
        &[_]ExprId{
            firstId,
            secondId,
        },
    );

    var registry = TempVarRegistry{};

    var tacky = Tacky.init(
        &arena,
        tree,
        &registry,
    );
    defer tacky.deinit();

    const result = try tacky.convertToTackyFunCall(.{
        .identifier = "add",
        .args = argumentIds,
    });

    try testing.expectEqual(
        @as(usize, 1),
        tacky.instructions.items.len,
    );

    switch (tacky.instructions.items[0]) {
        .FunCall => |call| {
            try testing.expectEqualStrings(
                "add",
                call.identifier,
            );

            try testing.expectEqual(
                @as(usize, 2),
                call.args.len,
            );

            switch (call.args[0]) {
                .Constant => |value| {
                    try testing.expectEqual(
                        @as(i64, 10),
                        value,
                    );
                },
                else => return error.ExpectedFirstConstant,
            }

            switch (call.args[1]) {
                .Constant => |value| {
                    try testing.expectEqual(
                        @as(i64, 20),
                        value,
                    );
                },
                else => return error.ExpectedSecondConstant,
            }

            switch (call.dst) {
                .Var => |destination| {
                    try testing.expect(
                        destination.name.len != 0,
                    );
                },
                else => return error.ExpectedCallDestination,
            }

            // convertToTackyFunCall() returns the same destination
            // that it stores in the FunCall instruction.
            switch (result) {
                .Var => |resultVar| {
                    switch (call.dst) {
                        .Var => |destination| {
                            try testing.expectEqualStrings(
                                destination.name,
                                resultVar.name,
                            );
                        },
                        else => unreachable,
                    }
                },
                else => return error.ExpectedResultTemporary,
            }
        },
        else => return error.ExpectedFunctionCall,
    }
}

test "tacky no argument function call emits empty args" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const tree = Tree.init(arena.allocator());
    var registry = TempVarRegistry{};

    var tacky = Tacky.init(
        &arena,
        tree,
        &registry,
    );
    defer tacky.deinit();

    _ = try tacky.convertToTackyFunCall(.{
        .identifier = "get_value",
        .args = null,
    });

    try testing.expectEqual(
        @as(usize, 1),
        tacky.instructions.items.len,
    );

    switch (tacky.instructions.items[0]) {
        .FunCall => |call| {
            try testing.expectEqualStrings(
                "get_value",
                call.identifier,
            );

            try testing.expectEqual(
                @as(usize, 0),
                call.args.len,
            );

            switch (call.dst) {
                .Var => {},
                else => return error.ExpectedCallDestination,
            }
        },
        else => return error.ExpectedFunctionCall,
    }
}

test "tacky return function call emits call then return" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const allocator = arena.allocator();

    var tree = Tree.init(allocator);

    const argumentId: ExprId = 1;

    try tree.appendExpr(argumentId, .{
        .Int = 4,
    });

    const argumentIds = try allocator.dupe(
        ExprId,
        &[_]ExprId{
            argumentId,
        },
    );

    const params = try ownedParams(
        allocator,
        &[_]FunctionParam{
            .{
                .variableType = .Void,
                .identifier = "",
            },
        },
    );

    const items = try ownedItems(
        allocator,
        &[_]BlockItem{
            .{
                .statement = .{
                    .Return = .{
                        .returnValue = .{
                            .FunctionCall = .{
                                .identifier = "square",
                                .args = argumentIds,
                            },
                        },
                    },
                },
            },
        },
    );

    try tree.appendFunction(.{
        .identifier = "main",
        .params = params,
        .body = .{
            .items = items,
        },
    });

    var registry = TempVarRegistry{};

    var tacky = Tacky.init(
        &arena,
        tree,
        &registry,
    );
    defer tacky.deinit();

    try tacky.convertToTacky();

    const program = tacky.tackyProgramOutput orelse
        return error.ExpectedTackyProgram;

    try testing.expectEqual(
        @as(usize, 1),
        program.functions.len,
    );

    const function = program.functions[0];

    // FunCall, explicit Return, fallback Return.
    try testing.expectEqual(
        @as(usize, 3),
        function.body.len,
    );

    var callDestination: ?[]const u8 = null;

    switch (function.body[0]) {
        .FunCall => |call| {
            try testing.expectEqualStrings(
                "square",
                call.identifier,
            );

            try testing.expectEqual(
                @as(usize, 1),
                call.args.len,
            );

            switch (call.args[0]) {
                .Constant => |value| {
                    try testing.expectEqual(
                        @as(i64, 4),
                        value,
                    );
                },
                else => return error.ExpectedConstantArgument,
            }

            switch (call.dst) {
                .Var => |destination| {
                    callDestination = destination.name;
                },
                else => return error.ExpectedCallDestination,
            }
        },
        else => return error.ExpectedFunctionCall,
    }

    switch (function.body[1]) {
        .Return => |ret| {
            switch (ret.val) {
                .Var => |returnVar| {
                    const expected = callDestination orelse
                        return error.MissingCallDestination;

                    try testing.expectEqualStrings(
                        expected,
                        returnVar.name,
                    );
                },
                else => return error.ExpectedTemporaryReturn,
            }
        },
        else => return error.ExpectedReturn,
    }

    switch (function.body[2]) {
        .Return => |ret| {
            switch (ret.val) {
                .Constant => |value| {
                    try testing.expectEqual(
                        @as(i64, 0),
                        value,
                    );
                },
                else => return error.ExpectedFallbackConstant,
            }
        },
        else => return error.ExpectedFallbackReturn,
    }
}

test "tacky local function declaration emits no instructions" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const allocator = arena.allocator();

    const tree = Tree.init(allocator);
    var registry = TempVarRegistry{};

    var tacky = Tacky.init(
        &arena,
        tree,
        &registry,
    );
    defer tacky.deinit();

    const params = try ownedParams(
        allocator,
        &[_]FunctionParam{
            .{
                .variableType = .Int,
                .identifier = "value",
            },
        },
    );

    const declaration = Declaration{
        .FuncDecl = .{
            .identifier = "helper",
            .params = params,
            .body = null,
        },
    };

    try tacky.declarationToTackyInstrs(declaration);

    try testing.expectEqual(
        @as(usize, 0),
        tacky.instructions.items.len,
    );
}

test "tacky generates multiple function definitions" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();

    const allocator = arena.allocator();

    var tree = Tree.init(allocator);

    const emptyParams1 = try ownedParams(
        allocator,
        &[_]FunctionParam{},
    );

    const firstItems = try ownedItems(
        allocator,
        &[_]BlockItem{
            .{
                .statement = .{
                    .Return = .{
                        .returnValue = .{ .Int = 1 },
                    },
                },
            },
        },
    );

    try tree.appendFunction(.{
        .identifier = "first",
        .params = emptyParams1,
        .body = .{
            .items = firstItems,
        },
    });

    const emptyParams2 = try ownedParams(
        allocator,
        &[_]FunctionParam{},
    );

    const secondItems = try ownedItems(
        allocator,
        &[_]BlockItem{
            .{
                .statement = .{
                    .Return = .{
                        .returnValue = .{ .Int = 2 },
                    },
                },
            },
        },
    );

    try tree.appendFunction(.{
        .identifier = "second",
        .params = emptyParams2,
        .body = .{
            .items = secondItems,
        },
    });

    var registry = TempVarRegistry{};

    var tacky = Tacky.init(
        &arena,
        tree,
        &registry,
    );
    defer tacky.deinit();

    try tacky.convertToTacky();

    const program = tacky.tackyProgramOutput orelse
        return error.ExpectedTackyProgram;

    try testing.expectEqual(
        @as(usize, 2),
        program.functions.len,
    );

    try testing.expectEqualStrings(
        "first",
        program.functions[0].identifier,
    );

    try testing.expectEqualStrings(
        "second",
        program.functions[1].identifier,
    );

    // Each definition has its explicit return plus fallback return.
    try testing.expectEqual(
        @as(usize, 2),
        program.functions[0].body.len,
    );

    try testing.expectEqual(
        @as(usize, 2),
        program.functions[1].body.len,
    );
}
