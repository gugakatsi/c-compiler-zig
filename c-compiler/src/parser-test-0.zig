const std = @import("std");
const testing = std.testing;

const tokens_mod = @import("./tokens.zig");
const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

const parser_mod = @import("./parser.zig");
const Parser = parser_mod.Parser;

fn tok(token_type: TokenType, word: []const u8) Token {
    return .{
        .tokenType = token_type,
        .word = word,
    };
}

test "parseInteger parses constant token" {
    var toks = [_]Token{
        tok(.CONSTANT, "123"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    const value = try parser.parseInteger();
    try testing.expectEqual(@as(i64, 123), value);
    try testing.expectEqual(@as(usize, 1), parser.tokenCursor);
}

test "parseExpression parses int expression" {
    var toks = [_]Token{
        tok(.CONSTANT, "42"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    const expr = try parser.parseExpression();

    switch (expr) {
        .Int => |value| try testing.expectEqual(@as(i64, 42), value),
        else => return error.ExpectedIntExpression,
    }

    try testing.expectEqual(@as(usize, 1), parser.tokenCursor);
}

test "parseStatement parses return statement" {
    var toks = [_]Token{
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "7"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .Return => |ret_stmt| {
            switch (ret_stmt.returnValue) {
                .Int => |value| try testing.expectEqual(@as(i64, 7), value),
                else => return error.ExpectedIntExpression,
            }
        },
    }

    try testing.expectEqual(@as(usize, 3), parser.tokenCursor);
}

test "parseFunction parses int main void return constant" {
    var toks = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "2"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    try parser.parseFunction();

    try testing.expectEqualStrings("main", parser.ast.rootFun.name);

    switch (parser.ast.rootFun.body) {
        .Return => |ret_stmt| {
            switch (ret_stmt.returnValue) {
                .Int => |value| try testing.expectEqual(@as(i64, 2), value),
                else => return error.ExpectedIntExpression,
            }
        },
    }

    try testing.expectEqual(@as(usize, 10), parser.tokenCursor);
}

test "parse parses full token stream" {
    var toks = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "99"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    try parser.parse();

    try testing.expectEqualStrings("main", parser.ast.rootFun.name);
    try testing.expectEqual(@as(usize, 10), parser.tokenCursor);
}

test "parse returns trailing tokens error" {
    var toks = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
        tok(.CONSTANT, "123"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    try testing.expectError(error.ParserTrailingTokens, parser.parse());
}

test "parseFunction fails when first token is not int keyword" {
    var toks = [_]Token{
        tok(.CONSTANT, "123"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    try testing.expectError(error.ParserExpectErrorWrongToken, parser.parseFunction());
}

test "parseStatement fails on unsupported statement" {
    var toks = [_]Token{
        tok(.IDENTIFIER, "x"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    try testing.expectError(error.ParserNoSuchStatement, parser.parseStatement());
}

test "parseExpression fails on malformed expression token" {
    var toks = [_]Token{
        tok(.IDENTIFIER, "abc"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    try testing.expectError(error.ParserMailFormedExpression, parser.parseExpression());
}

test "parseInteger fails on invalid integer text" {
    var toks = [_]Token{
        tok(.CONSTANT, "abc"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    try testing.expectError(error.InvalidCharacter, parser.parseInteger());
}

test "parse fails on missing semicolon after return expression" {
    var toks = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "2"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    try testing.expectError(error.ParserExpectErrorWrongToken, parser.parse());
}

test "parse fails when function parameter list is not void" {
    var toks = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.INT_KEYW, "int"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "2"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(testing.allocator, toks[0..]);
    defer parser.deinit();

    try testing.expectError(error.ParserExpectErrorWrongToken, parser.parse());
}

// TODO: enable after unary-expression fix.
// Right now parseUnaryOp does not advance, so these recurse forever / misbehave.
//
// test "parseExpression parses unary negate" {
//     var toks = [_]Token{
//         tok(.NEGATE_OP, "-"),
//         tok(.CONSTANT, "5"),
//     };
//
//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();
//
//     const expr = try parser.parseExpression();
//
//     switch (expr) {
//         .UnaryOperand => |u| {
//             switch (u.operator) {
//                 .Negate => {},
//                 else => return error.ExpectedNegateOp,
//             }
//         },
//         else => return error.ExpectedUnaryExpression,
//     }
// }
//
// test "parseExpression parses unary complement" {
//     var toks = [_]Token{
//         tok(.COMPLEMENT_OP, "~"),
//         tok(.CONSTANT, "5"),
//     };
//
//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();
//
//     const expr = try parser.parseExpression();
//
//     switch (expr) {
//         .UnaryOperand => |u| {
//             switch (u.operator) {
//                 .Complement => {},
//                 else => return error.ExpectedComplementOp,
//             }
//         },
//         else => return error.ExpectedUnaryExpression,
//     }
// }
