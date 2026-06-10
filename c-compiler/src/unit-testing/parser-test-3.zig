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
    return .{
        .tokenType = t,
        .word = word,
    };
}

test "parse empty main function" {
    const allocator = std.testing.allocator;

    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(allocator, &tokens);
    defer parser.deinit();

    try parser.parse();

    try std.testing.expectEqualStrings("main", parser.ast.rootFun.name);
    try std.testing.expectEqual(@as(usize, 0), parser.ast.rootFun.body.len);
}

test "parse return constant" {
    const allocator = std.testing.allocator;

    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "42"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(allocator, &tokens);
    defer parser.deinit();

    try parser.parse();

    try std.testing.expectEqual(@as(usize, 1), parser.ast.rootFun.body.len);

    const item = parser.ast.rootFun.body[0];
    switch (item) {
        .statement => |stmt| switch (stmt) {
            .Return => |ret| switch (ret.returnValue) {
                .Int => |value| try std.testing.expectEqual(@as(i64, 42), value),
                else => return error.ExpectedIntExpression,
            },
            else => return error.ExpectedReturnStatement,
        },
        else => return error.ExpectedStatement,
    }
}

test "parse declaration without initializer" {
    const allocator = std.testing.allocator;

    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),

        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "x"),
        tok(.SEMICOLON, ";"),

        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(allocator, &tokens);
    defer parser.deinit();

    try parser.parse();

    const item = parser.ast.rootFun.body[0];
    switch (item) {
        .declaration => |decl| {
            try std.testing.expectEqualStrings("x", decl.identifier);
            try std.testing.expect(decl.init == null);
        },
        else => return error.ExpectedDeclaration,
    }
}

test "parse declaration with initializer" {
    const allocator = std.testing.allocator;

    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),

        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "x"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "5"),
        tok(.SEMICOLON, ";"),

        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(allocator, &tokens);
    defer parser.deinit();

    try parser.parse();

    const item = parser.ast.rootFun.body[0];
    switch (item) {
        .declaration => |decl| {
            try std.testing.expectEqualStrings("x", decl.identifier);
            try std.testing.expect(decl.init != null);

            const expr = parser.ast.getExpr(decl.init.?).?;
            switch (expr) {
                .Int => |value| try std.testing.expectEqual(@as(i64, 5), value),
                else => return error.ExpectedInitializerInt,
            }
        },
        else => return error.ExpectedDeclaration,
    }
}

test "parse binary precedence multiplication before addition" {
    const allocator = std.testing.allocator;

    const tokens = [_]Token{
        tok(.CONSTANT, "1"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "2"),
        tok(.ASTERISK, "*"),
        tok(.CONSTANT, "3"),
    };

    var parser = Parser.init(allocator, &tokens);
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    switch (expr) {
        .BinaryOp => |bin| {
            try std.testing.expectEqual(.Add, bin.operator);

            const right = parser.ast.getExpr(bin.right).?;
            switch (right) {
                .BinaryOp => |right_bin| {
                    try std.testing.expectEqual(.Multiply, right_bin.operator);
                },
                else => return error.ExpectedMultiplyOnRight,
            }
        },
        else => return error.ExpectedBinaryExpression,
    }
}

test "parse assignment expression" {
    const allocator = std.testing.allocator;

    const tokens = [_]Token{
        tok(.IDENTIFIER, "x"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "10"),
    };

    var parser = Parser.init(allocator, &tokens);
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    switch (expr) {
        .Assignment => |assign| {
            const left = parser.ast.getExpr(assign.leftExpr).?;
            const right = parser.ast.getExpr(assign.rightExpr).?;

            switch (left) {
                .Var => |v| try std.testing.expectEqualStrings("x", v.identifier),
                else => return error.ExpectedVarLeftSide,
            }

            switch (right) {
                .Int => |value| try std.testing.expectEqual(@as(i64, 10), value),
                else => return error.ExpectedIntRightSide,
            }
        },
        else => return error.ExpectedAssignment,
    }
}

test "reject invalid assignment left side" {
    const allocator = std.testing.allocator;

    const tokens = [_]Token{
        tok(.CONSTANT, "1"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "2"),
    };

    var parser = Parser.init(allocator, &tokens);
    defer parser.deinit();

    try std.testing.expectError(error.ParserInvalidLvalue, parser.parseExpression(0));
}

test "reject trailing tokens after function" {
    const allocator = std.testing.allocator;

    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.CLOSE_BRACE, "}"),
        tok(.CONSTANT, "123"),
    };

    var parser = Parser.init(allocator, &tokens);
    defer parser.deinit();

    try std.testing.expectError(error.ParserTrailingTokens, parser.parse());
}
