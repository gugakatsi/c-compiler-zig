// Binary OPS test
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

fn fullProgramExprTokens(expr_tokens: []const Token, out: *std.ArrayList(Token)) !void {
    try out.appendSlice(testing.allocator, &[_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
    });

    try out.appendSlice(testing.allocator, expr_tokens);

    try out.appendSlice(testing.allocator, &[_]Token{
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    });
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

test "parseFactor parses integer" {
    const toks = [_]Token{tok(.CONSTANT, "123")};

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    const expr = try parser.parseFactor();
    try expectInt(expr, 123);
    try testing.expectEqual(@as(usize, 1), parser.tokenCursor);
}

test "parseFactor parses unary negation" {
    const toks = [_]Token{
        tok(.NEGATION_OP, "-"),
        tok(.CONSTANT, "5"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    const expr = try parser.parseFactor();

    try expectUnary(expr, .NEGATE);
    try testing.expectEqual(@as(usize, 2), parser.tokenCursor);
}

test "parseFactor parses unary complement" {
    const toks = [_]Token{
        tok(.COMPLEMENT_OP, "~"),
        tok(.CONSTANT, "12"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    const expr = try parser.parseFactor();

    try expectUnary(expr, .COMPLEMENT);
    try testing.expectEqual(@as(usize, 2), parser.tokenCursor);
}

test "parseFactor parses nested unary chain" {
    const toks = [_]Token{
        tok(.NEGATION_OP, "-"),
        tok(.COMPLEMENT_OP, "~"),
        tok(.NEGATION_OP, "-"),
        tok(.CONSTANT, "3"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    const expr = try parser.parseFactor();

    try expectUnary(expr, .NEGATE);
    try testing.expectEqual(@as(usize, 4), parser.tokenCursor);
}

test "parseFactor parses parenthesized integer" {
    const toks = [_]Token{
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "42"),
        tok(.CLOSE_PARENTH, ")"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    const expr = try parser.parseFactor();

    try expectInt(expr, 42);
    try testing.expectEqual(@as(usize, 3), parser.tokenCursor);
}

test "parseExpression parses addition" {
    const toks = [_]Token{
        tok(.CONSTANT, "1"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "2"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    try expectBinary(expr, .Add);
    try testing.expectEqual(@as(usize, 3), parser.tokenCursor);
}

test "parseExpression respects multiply precedence over add" {
    const toks = [_]Token{
        tok(.CONSTANT, "1"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "2"),
        tok(.ASTERISK, "*"),
        tok(.CONSTANT, "3"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    try expectBinary(expr, .Add);

    switch (expr) {
        .BinaryOp => |b| {
            const right = parser.ast.getExpr(b.right) orelse return error.MissingRightExpr;
            try expectBinary(right, .Multiply);
        },
        else => return error.ExpectedBinary,
    }

    try testing.expectEqual(@as(usize, 5), parser.tokenCursor);
}

test "parseExpression parses parenthesized precedence override" {
    const toks = [_]Token{
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "1"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "2"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.ASTERISK, "*"),
        tok(.CONSTANT, "3"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    try expectBinary(expr, .Multiply);

    switch (expr) {
        .BinaryOp => |b| {
            const left = parser.ast.getExpr(b.left) orelse return error.MissingLeftExpr;
            try expectBinary(left, .Add);
        },
        else => return error.ExpectedBinary,
    }

    try testing.expectEqual(@as(usize, 7), parser.tokenCursor);
}

test "parseExpression parses left associative subtraction" {
    const toks = [_]Token{
        tok(.CONSTANT, "10"),
        tok(.NEGATION_OP, "-"),
        tok(.CONSTANT, "3"),
        tok(.NEGATION_OP, "-"),
        tok(.CONSTANT, "2"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    try expectBinary(expr, .Subtract);

    switch (expr) {
        .BinaryOp => |b| {
            const left = parser.ast.getExpr(b.left) orelse return error.MissingLeftExpr;
            try expectBinary(left, .Subtract);
        },
        else => {
            std.debug.print("LEFT {any}", .{expr});
            return error.ExpectedBinary;
        },
    }

    try testing.expectEqual(@as(usize, 5), parser.tokenCursor);
}

test "parseExpression parses all binary operator families" {
    const toks = [_]Token{
        tok(.CONSTANT, "20"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "4"),
        tok(.ASTERISK, "*"),
        tok(.CONSTANT, "3"),
        tok(.FORWARD_SLASH, "/"),
        tok(.CONSTANT, "2"),
        tok(.PERCENT_SIGN, "%"),
        tok(.CONSTANT, "5"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    _ = try parser.parseExpression(0);

    try testing.expectEqual(@as(usize, toks.len), parser.tokenCursor);
    // try testing.expect(parser.ast.exprStorage.count() > 0);
}

test "parse full function return binary expression" {
    const expr_toks = [_]Token{
        tok(.CONSTANT, "1"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "2"),
        tok(.ASTERISK, "*"),
        tok(.CONSTANT, "3"),
    };

    var toks = std.ArrayList(Token).empty;
    defer toks.deinit(testing.allocator);

    try fullProgramExprTokens(expr_toks[0..], &toks);

    var parser = Parser.init(testing.allocator, toks.items);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    try parser.parse();

    try testing.expectEqualStrings("main", parser.ast.rootFun.name);

    switch (parser.ast.rootFun.body) {
        .Return => |ret| try expectBinary(ret.returnValue, .Add),
    }
}

test "parse full function return nested unary binary expression" {
    const expr_toks = [_]Token{
        tok(.NEGATION_OP, "-"),
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "1"),
        tok(.PLUS_SIGN, "+"),
        tok(.COMPLEMENT_OP, "~"),
        tok(.CONSTANT, "2"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.ASTERISK, "*"),
        tok(.CONSTANT, "3"),
    };

    var toks = std.ArrayList(Token).empty;
    defer toks.deinit(testing.allocator);

    try fullProgramExprTokens(expr_toks[0..], &toks);

    var parser = Parser.init(testing.allocator, toks.items);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    try parser.parse();

    switch (parser.ast.rootFun.body) {
        .Return => |ret| try expectBinary(ret.returnValue, .Multiply),
    }
}

test "parse rejects missing expression after return" {
    const toks = [_]Token{
        tok(.RETURN_KEYW, "return"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    try testing.expectError(error.ParserMailFormedExpression, parser.parseStatement());
}

test "parse rejects missing closing parenthesis" {
    const toks = [_]Token{
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "1"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "2"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    try testing.expectError(error.ParserUnexpectedEOF, parser.parseFactor());
}

test "parse rejects malformed factor" {
    const toks = [_]Token{
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "1"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    try testing.expectError(error.ParserMailFormedExpression, parser.parseFactor());
}

test "parse rejects trailing tokens after function" {
    const expr_toks = [_]Token{
        tok(.CONSTANT, "1"),
    };

    var toks = std.ArrayList(Token).empty;
    defer toks.deinit(testing.allocator);

    try fullProgramExprTokens(expr_toks[0..], &toks);
    try toks.append(testing.allocator, tok(.CONSTANT, "999"));

    var parser = Parser.init(testing.allocator, toks.items);
    // try parser.operatorPrecMap.populatePrecMap();
    // defer parser.operatorPrecMap.deinit();
    defer parser.deinit();

    try testing.expectError(error.ParserTrailingTokens, parser.parse());
}
