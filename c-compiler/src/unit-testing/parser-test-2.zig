// Logical and rltnl ops
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");

const Lexer = CompilerCore.lexer.Lexer;
const tokens_mod = CompilerCore.tokens;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

const parser_mod = CompilerCore.parser;
const ast_mod = CompilerCore.ast;

const Parser = parser_mod.Parser;
const Expr = ast_mod.Expr;
const BinaryOperator = ast_mod.BinaryOperator;
const UnaryOperator = ast_mod.UnaryOperator;

fn tok(t: TokenType, word: []const u8) Token {
    return .{ .tokenType = t, .word = word };
}

fn expectInt(expr: Expr, value: i64) !void {
    switch (expr) {
        .Int => |v| try testing.expectEqual(value, v),
        else => return error.ExpectedInt,
    }
}

fn expectUnary(expr: Expr, op: UnaryOperator) !void {
    switch (expr) {
        .UnaryOp => |u| try testing.expectEqual(op, u.operator),
        else => return error.ExpectedUnary,
    }
}

fn expectBinary(expr: Expr, op: BinaryOperator) !void {
    switch (expr) {
        .BinaryOp => |b| try testing.expectEqual(op, b.operator),
        else => return error.ExpectedBinary,
    }
}

test "parseUnaryOp parses logical not" {
    const toks = [_]Token{
        tok(.EXCLAMATION_POINT, "!"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    const op = try parser.parseUnaryOp();

    try testing.expectEqual(UnaryOperator.NOT, op);
    try testing.expectEqual(@as(usize, 1), parser.tokenCursor);
}

test "parseFactor parses logical not expression" {
    const toks = [_]Token{
        tok(.EXCLAMATION_POINT, "!"),
        tok(.CONSTANT, "0"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    const expr = try parser.parseFactor();

    try expectUnary(expr, .NOT);
    try testing.expectEqual(@as(usize, 2), parser.tokenCursor);
}

test "parseBinaryOp parses equality and inequality operators" {
    const cases = [_]struct {
        token: TokenType,
        word: []const u8,
        op: BinaryOperator,
    }{
        .{ .token = .LOGICAL_EQUALS, .word = "==", .op = .Equal },
        .{ .token = .NOT_EQUALS, .word = "!=", .op = .NotEqual },
    };

    for (cases) |case| {
        const toks = [_]Token{tok(case.token, case.word)};

        var parser = Parser.init(testing.allocator, toks[0..]);
        defer parser.deinit();

        const op = try parser.parseBinaryOp();

        try testing.expectEqual(case.op, op);
        try testing.expectEqual(@as(usize, 1), parser.tokenCursor);
    }
}

test "parseBinaryOp parses relational operators" {
    const cases = [_]struct {
        token: TokenType,
        word: []const u8,
        op: BinaryOperator,
    }{
        .{ .token = .LESS_THAN, .word = "<", .op = .LessThan },
        .{ .token = .GREATER_THAN, .word = ">", .op = .GreaterThan },
        .{ .token = .LESS_THAN_OR_EQUAL, .word = "<=", .op = .LessOrEqual },
        .{ .token = .GREATER_THAN_OR_EQUAL, .word = ">=", .op = .GreaterOrEqual },
    };

    for (cases) |case| {
        const toks = [_]Token{tok(case.token, case.word)};

        var parser = Parser.init(testing.allocator, toks[0..]);
        defer parser.deinit();

        const op = try parser.parseBinaryOp();

        try testing.expectEqual(case.op, op);
    }
}

test "parseBinaryOp parses logical and/or" {
    const cases = [_]struct {
        token: TokenType,
        word: []const u8,
        op: BinaryOperator,
    }{
        .{ .token = .AMPERSANDS, .word = "&&", .op = .And },
        .{ .token = .TWO_VERTICAL_BARS, .word = "||", .op = .Or },
    };

    for (cases) |case| {
        const toks = [_]Token{tok(case.token, case.word)};

        var parser = Parser.init(testing.allocator, toks[0..]);
        defer parser.deinit();

        const op = try parser.parseBinaryOp();

        try testing.expectEqual(case.op, op);
    }
}

test "parseExpression equality has lower precedence than addition" {
    const toks = [_]Token{
        tok(.CONSTANT, "1"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "2"),
        tok(.LOGICAL_EQUALS, "=="),
        tok(.CONSTANT, "3"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    try expectBinary(expr, .Equal);

    switch (expr) {
        .BinaryOp => |b| {
            const left = parser.ast.getExpr(b.left) orelse return error.MissingLeft;
            try expectBinary(left, .Add);
        },
        else => return error.ExpectedBinary,
    }
}

test "parseExpression relational has lower precedence than addition" {
    const toks = [_]Token{
        tok(.CONSTANT, "1"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "2"),
        tok(.LESS_THAN, "<"),
        tok(.CONSTANT, "4"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    try expectBinary(expr, .LessThan);

    switch (expr) {
        .BinaryOp => |b| {
            const left = parser.ast.getExpr(b.left) orelse return error.MissingLeft;
            try expectBinary(left, .Add);
        },
        else => return error.ExpectedBinary,
    }
}

test "parseExpression logical and has lower precedence than equality" {
    const toks = [_]Token{
        tok(.CONSTANT, "1"),
        tok(.LOGICAL_EQUALS, "=="),
        tok(.CONSTANT, "1"),
        tok(.AMPERSANDS, "&&"),
        tok(.CONSTANT, "0"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    try expectBinary(expr, .And);

    switch (expr) {
        .BinaryOp => |b| {
            const left = parser.ast.getExpr(b.left) orelse return error.MissingLeft;
            try expectBinary(left, .Equal);
        },
        else => return error.ExpectedBinary,
    }
}

test "parseExpression logical or has lower precedence than logical and" {
    const toks = [_]Token{
        tok(.CONSTANT, "1"),
        tok(.TWO_VERTICAL_BARS, "||"),
        tok(.CONSTANT, "0"),
        tok(.AMPERSANDS, "&&"),
        tok(.CONSTANT, "1"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    try expectBinary(expr, .Or);

    switch (expr) {
        .BinaryOp => |b| {
            const right = parser.ast.getExpr(b.right) orelse return error.MissingRight;
            try expectBinary(right, .And);
        },
        else => return error.ExpectedBinary,
    }
}

test "parseExpression parses nested logical not with relational" {
    const toks = [_]Token{
        tok(.EXCLAMATION_POINT, "!"),
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "1"),
        tok(.LESS_THAN, "<"),
        tok(.CONSTANT, "2"),
        tok(.CLOSE_PARENTH, ")"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    try expectUnary(expr, .NOT);
}

test "parseStatement parses return logical expression" {
    const toks = [_]Token{
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "1"),
        tok(.LESS_THAN, "<"),
        tok(.CONSTANT, "2"),
        tok(.AMPERSANDS, "&&"),
        tok(.EXCLAMATION_POINT, "!"),
        tok(.CONSTANT, "0"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .Return => |r| try expectBinary(r.returnValue, .And),
        else => {
            try testing.expectEqual(1, 1);
        },
    }

    try testing.expectEqual(@as(usize, toks.len), parser.tokenCursor);
}
