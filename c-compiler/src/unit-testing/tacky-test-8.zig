// Chapter 10: TACKY static storage, linkage and function lowering.
const std = @import("std");
const testing = std.testing;
const CompilerCore = @import("compiler-core");
const trees = CompilerCore.ast;
const sem = CompilerCore.semAnalysis;
const temps = CompilerCore.tempRegistries;
const ir = CompilerCore.tacky;

const Fixture = struct {
    arena: std.heap.ArenaAllocator = std.heap.ArenaAllocator.init(testing.allocator),
    registry: temps.TempVarRegistry = .{},
    tree: trees.Tree = undefined,

    fn init(self: *Fixture) void {
        self.tree = trees.Tree.init(self.arena.allocator());
    }

    fn deinit(self: *Fixture) void {
        self.tree.deinit();
        self.arena.deinit();
    }

    fn object(self: *Fixture, name: []const u8, sc: ?trees.StorageClass, value: ?i64) !void {
        const id: trees.ExprId = @intCast(self.tree.declarations.items.len + 100);
        if (value) |v| try self.tree.appendExpr(id, .{ .Int = v });
        try self.tree.appendDeclaration(.{ .VarDecl = .{
            .identifier = name,
            .storageClass = sc,
            .init = if (value != null) id else null,
        } });
    }

    fn function(self: *Fixture, name: []const u8, sc: ?trees.StorageClass, body: ?[]const trees.BlockItem) !void {
        try self.tree.appendDeclaration(.{ .FuncDecl = .{
            .identifier = name,
            .storageClass = sc,
            .params = &.{},
            .body = if (body) |items| .{ .items = try self.arena.allocator().dupe(trees.BlockItem, items) } else null,
        } });
    }

    // The fixture arena owns the returned definitions and resolved names.
    fn lower(self: *Fixture) ![]const ir.TackyTopLevel {
        var sa = sem.SemanticAnalysis.init(&self.arena, self.tree, &self.registry);
        defer sa.deinit() catch unreachable;
        try sa.resolve();
        try sa.resolveStatementLabels();
        try sa.typeCheck();
        var gen = ir.Tacky.init(&self.arena, sa.transformedAst, &self.registry);
        defer gen.deinit();
        try gen.convertToTacky(&sa.symTable);
        return (gen.tackyProgramOutput orelse return error.MissingProgram).functions;
    }
};

fn ret(expr: trees.Expr) trees.BlockItem {
    return .{ .statement = .{ .Return = .{ .returnValue = expr } } };
}

fn ref(name: []const u8) trees.Expr {
    return .{ .Var = .{ .identifier = name } };
}

fn local(name: []const u8, sc: ?trees.StorageClass, id: ?trees.ExprId) trees.BlockItem {
    return .{ .declaration = .{ .VarDecl = .{ .identifier = name, .storageClass = sc, .init = id } } };
}

// Static definitions come from a hash map, so their order is unspecified.
fn expectObject(defs: []const ir.TackyTopLevel, name: []const u8, global: bool, value: i64) !void {
    var count: usize = 0;
    for (defs) |def| {
        if (def != .StaticVariable) continue;
        const obj = def.StaticVariable;
        if (!std.mem.eql(u8, name, obj.identifier)) continue;
        try testing.expectEqual(global, obj.global);
        try testing.expectEqual(value, obj.init);
        count += 1;
    }
    try testing.expectEqual(@as(usize, 1), count);
}

fn findFun(defs: []const ir.TackyTopLevel, name: []const u8) !ir.TackyFunction {
    for (defs) |def| {
        if (def == .Function and std.mem.eql(u8, name, def.Function.identifier)) return def.Function;
    }
    return error.MissingFunction;
}

test "tentative file object becomes zero" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", null, null);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 1), defs.len);
    try expectObject(defs, "x", true, 0);
}

test "static tentative object becomes internal zero" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", .STATIC, null);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 1), defs.len);
    try expectObject(defs, "x", false, 0);
}

test "extern declaration alone allocates no storage" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", .EXTERN, null);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 0), defs.len);
}

test "initialized extern is a definition" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", .EXTERN, 11);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 1), defs.len);
    try expectObject(defs, "x", true, 11);
}

test "explicit zero is still a definition" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", null, 0);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 1), defs.len);
    try expectObject(defs, "x", true, 0);
}

test "initialized static object retains value" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", .STATIC, 11);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 1), defs.len);
    try expectObject(defs, "x", false, 11);
}

test "ordinary definition has external linkage" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", null, 11);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 1), defs.len);
    try expectObject(defs, "x", true, 11);
}

test "repeated tentative declarations produce one object" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", null, null);
    try f.object("x", null, null);
    try f.object("x", null, null);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 1), defs.len);
    try expectObject(defs, "x", true, 0);
}

test "extern after tentative preserves storage" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", null, null);
    try f.object("x", .EXTERN, null);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 1), defs.len);
    try expectObject(defs, "x", true, 0);
}

test "definition replaces tentative and survives extern" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", null, null);
    try f.object("x", null, 11);
    try f.object("x", .EXTERN, null);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 1), defs.len);
    try expectObject(defs, "x", true, 11);
}

test "extern inherits internal linkage from static" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", .STATIC, null);
    try f.object("x", .EXTERN, 11);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 1), defs.len);
    try expectObject(defs, "x", false, 11);
}

test "static definition survives later tentative" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", .STATIC, 11);
    try f.object("x", .STATIC, null);
    const defs = try f.lower();
    try testing.expectEqual(@as(usize, 1), defs.len);
    try expectObject(defs, "x", false, 11);
}

test "prototype emits no function" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.function("foo", null, null);
    try testing.expect((try f.lower()).len == 0);
}

test "static prototype gives plain definition internal linkage" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.function("foo", .STATIC, null);
    try f.function("foo", null, &.{});
    const defs = try f.lower();
    try testing.expect(defs.len == 1);
    try testing.expect(!(try findFun(defs, "foo")).global);
}

test "external main gets implicit return zero" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.function("main", null, &.{});
    const fun = try findFun(try f.lower(), "main");
    try testing.expect(fun.global and fun.params.len == 0);
    try testing.expect(fun.body.len == 1);
    try testing.expectEqual(@as(i64, 0), fun.body[0].Return.val.Constant);
}

test "uninitialized static local gets zero storage" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.function("f", null, &.{ local("n", .STATIC, null), ret(ref("n")) });
    const defs = try f.lower();
    try testing.expect(defs.len == 2);
    const body = (try findFun(defs, "f")).body;
    try testing.expect(body.len == 2 and body[0] == .Return);
    const name = body[0].Return.val.Var.name;
    try testing.expect(!std.mem.eql(u8, name, "n"));
    try expectObject(defs, name, false, 0);
}

test "static local has no runtime initialization copy" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.tree.appendExpr(1, .{ .Int = 5 });
    try f.function("f", null, &.{ local("n", .STATIC, 1), ret(ref("n")) });
    const defs = try f.lower();
    try testing.expect(defs.len == 2);
    const body = (try findFun(defs, "f")).body;
    try testing.expect(body.len == 2 and body[0] == .Return);
    const name = body[0].Return.val.Var.name;
    try testing.expect(!std.mem.eql(u8, name, "n"));
    try expectObject(defs, name, false, 5);
}

test "block extern refers to original symbol without defining it" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.function("f", null, &.{ local("x", .EXTERN, null), ret(ref("x")) });
    const defs = try f.lower();
    try testing.expect(defs.len == 1);
    const body = (try findFun(defs, "f")).body;
    try testing.expect(body.len == 2);
    try testing.expectEqualStrings("x", body[0].Return.val.Var.name);
}

test "same named static locals and file object have distinct storage" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.object("x", null, 42);
    try f.tree.appendExpr(1, .{ .Int = 3 });
    try f.tree.appendExpr(2, .{ .Int = 9 });
    try f.function("a", null, &.{ local("x", .STATIC, 1), ret(ref("x")) });
    try f.function("b", null, &.{ local("x", .STATIC, 2), ret(ref("x")) });
    const defs = try f.lower();
    try testing.expect(defs.len == 5);
    const a = (try findFun(defs, "a")).body[0].Return.val.Var.name;
    const b = (try findFun(defs, "b")).body[0].Return.val.Var.name;
    try testing.expect(!std.mem.eql(u8, a, b));
    try expectObject(defs, "x", true, 42);
    try expectObject(defs, a, false, 3);
    try expectObject(defs, b, false, 9);
}

test "automatic initialized local emits a copy but no static object" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.tree.appendExpr(1, .{ .Int = 12 });
    try f.function("f", null, &.{ local("x", null, 1), ret(ref("x")) });
    const defs = try f.lower();
    try testing.expect(defs.len == 1);
    const body = (try findFun(defs, "f")).body;
    try testing.expect(body.len == 3 and body[0] == .Copy);
    try testing.expectEqual(@as(i64, 12), body[0].Copy.src.Constant);
    try testing.expectEqualStrings(body[0].Copy.dst.Var.name, body[1].Return.val.Var.name);
}

test "counter increments persistent storage without resetting it" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    try f.tree.appendExpr(1, .{ .Int = 5 });
    try f.tree.appendExpr(2, ref("n"));
    try f.tree.appendExpr(3, .{ .Int = 1 });
    try f.tree.appendExpr(4, .{ .BinaryOp = .{ .operator = .Add, .left = 2, .right = 3 } });
    try f.tree.appendExpr(5, ref("n"));
    try f.function("counter", .STATIC, &.{
        local("n", .STATIC, 1),
        .{ .statement = .{ .Expression = .{ .Assignment = .{ .leftExpr = 5, .rightExpr = 4 } } } },
        ret(ref("n")),
    });
    const defs = try f.lower();
    const fun = try findFun(defs, "counter");
    try testing.expect(!fun.global and fun.body.len == 4);
    const op = fun.body[0].BinaryOp;
    try testing.expect(op.operator == .ADDITION and op.src2.Constant == 1);
    const name = op.src1.Var.name;
    try expectObject(defs, name, false, 5);
    try testing.expectEqualStrings(op.dst.Var.name, fun.body[1].Copy.src.Var.name);
    try testing.expectEqualStrings(name, fun.body[1].Copy.dst.Var.name);
    try testing.expectEqualStrings(name, fun.body[2].Return.val.Var.name);
}

test "function call passes static object and returns result temporary" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    const a = f.arena.allocator();
    try f.object("x", .STATIC, 6);
    try f.tree.appendExpr(1, ref("x"));
    try f.tree.appendDeclaration(.{ .FuncDecl = .{
        .identifier = "identity",
        .params = try a.dupe(trees.FunctionParam, &.{.{ .identifier = "n", .variableType = .Int }}),
        .body = .{ .items = try a.dupe(trees.BlockItem, &.{ret(ref("n"))}) },
    } });
    try f.function("main", null, &.{ret(.{ .FunctionCall = .{ .identifier = "identity", .args = try a.dupe(trees.ExprId, &.{1}) } })});
    const defs = try f.lower();
    try expectObject(defs, "x", false, 6);
    const id = try findFun(defs, "identity");
    try testing.expect(id.params.len == 1);
    try testing.expectEqualStrings(id.params[0].identifier, id.body[0].Return.val.Var.name);
    const body = (try findFun(defs, "main")).body;
    try testing.expect(body.len == 3);
    const call = body[0].FunCall;
    try testing.expectEqualStrings("identity", call.identifier);
    try testing.expect(call.args.len == 1);
    try testing.expectEqualStrings("x", call.args[0].Var.name);
    try testing.expectEqualStrings(call.dst.Var.name, body[1].Return.val.Var.name);
}

test "direct function conversion rejects missing symbol" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    var symbols = sem.SymbolTable.init(f.arena.allocator());
    defer symbols.deinit() catch unreachable;

    var gen = ir.Tacky.init(&f.arena, f.tree, &f.registry);
    defer gen.deinit();
    try testing.expectError(error.TackyMissingFunctionSymbol, gen.convertToTackyFun(.{
        .identifier = "f",
        .params = &.{},
        .body = .{ .items = &.{} },
    }, &symbols));
}

test "direct function conversion rejects object instead of function" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    var symbols = sem.SymbolTable.init(f.arena.allocator());
    defer symbols.deinit() catch unreachable;
    try symbols.appendSym("f", .{ .typeT = .Int, .attr = .LocalAttr });
    var gen = ir.Tacky.init(&f.arena, f.tree, &f.registry);
    defer gen.deinit();
    try testing.expectError(error.TackyInvalidFunctionSymbol, gen.convertToTackyFun(.{
        .identifier = "f",
        .params = &.{},
        .body = .{ .items = &.{} },
    }, &symbols));
}

test "direct function conversion rejects prototype instead of definition" {
    var f = Fixture{};
    f.init();
    defer f.deinit();
    var symbols = sem.SymbolTable.init(f.arena.allocator());
    defer symbols.deinit() catch unreachable;

    var gen = ir.Tacky.init(&f.arena, f.tree, &f.registry);
    defer gen.deinit();
    try testing.expectError(error.TackyFunctionHasNoBody, gen.convertToTackyFun(.{
        .identifier = "f",
        .params = &.{},
        .body = null,
    }, &symbols));
}
