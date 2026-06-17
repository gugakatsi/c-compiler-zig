// ch6 if-else
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");

const Lexer = CompilerCore.lexer.Lexer;
const tokens_mod = CompilerCore.tokens;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

fn makeLexer(input: []const u8) Lexer {
    return .{
        .allocator = std.testing.allocator,
        .inputFileName = "test.c",
        .outputFileName = "test.s",
        .inputContent = input,
        .inputCursor = 0,
        .tokens = .empty,
        .tokenCursor = 0,
    };
}

fn expectToken(l: *Lexer, index: usize, token_type: TokenType, word: []const u8) !void {
    try std.testing.expect(index < l.tokens.items.len);
    try std.testing.expectEqual(token_type, l.tokens.items[index].tokenType);
    try std.testing.expectEqualStrings(word, l.tokens.items[index].word);
}

test "lex simple return function" {
    var l = makeLexer("int main(void) { return 42; }");
    defer l.tokens.deinit(std.testing.allocator);

    try l.tokenize();

    try std.testing.expectEqual(@as(usize, 10), l.tokens.items.len);

    try expectToken(&l, 0, .INT_KEYW, "int");
    try expectToken(&l, 1, .IDENTIFIER, "main");
    try expectToken(&l, 2, .OPEN_PARENTH, "(");
    try expectToken(&l, 3, .VOID_KEYW, "void");
    try expectToken(&l, 4, .CLOSE_PARENTH, ")");
    try expectToken(&l, 5, .OPEN_BRACE, "{");
    try expectToken(&l, 6, .RETURN_KEYW, "return");
    try expectToken(&l, 7, .CONSTANT, "42");
    try expectToken(&l, 8, .SEMICOLON, ";");
    try expectToken(&l, 9, .CLOSE_BRACE, "}");
}

test "lex if else keywords" {
    var l = makeLexer("if else iff elsex");
    defer l.tokens.deinit(std.testing.allocator);

    try l.tokenize();

    try std.testing.expectEqual(@as(usize, 4), l.tokens.items.len);

    try expectToken(&l, 0, .IF_KEYW, "if");
    try expectToken(&l, 1, .ELSE_KEYW, "else");
    try expectToken(&l, 2, .IDENTIFIER, "iff");
    try expectToken(&l, 3, .IDENTIFIER, "elsex");
}

test "lex ternary tokens" {
    var l = makeLexer("x ? 1 : 2");
    defer l.tokens.deinit(std.testing.allocator);

    try l.tokenize();

    try std.testing.expectEqual(@as(usize, 5), l.tokens.items.len);

    try expectToken(&l, 0, .IDENTIFIER, "x");
    try expectToken(&l, 1, .QUESTION_MARK, "?");
    try expectToken(&l, 2, .CONSTANT, "1");
    try expectToken(&l, 3, .COLON, ":");
    try expectToken(&l, 4, .CONSTANT, "2");
}

test "lex assignment and equality operators" {
    var l = makeLexer("x = 1 == y != 2");
    defer l.tokens.deinit(std.testing.allocator);

    try l.tokenize();

    try expectToken(&l, 0, .IDENTIFIER, "x");
    try expectToken(&l, 1, .EQUALS, "=");
    try expectToken(&l, 2, .CONSTANT, "1");
    try expectToken(&l, 3, .LOGICAL_EQUALS, "==");
    try expectToken(&l, 4, .IDENTIFIER, "y");
    try expectToken(&l, 5, .NOT_EQUALS, "!=");
    try expectToken(&l, 6, .CONSTANT, "2");
}

test "lex arithmetic operators" {
    var l = makeLexer("a + b - c * d / e % f");
    defer l.tokens.deinit(std.testing.allocator);

    try l.tokenize();

    try expectToken(&l, 0, .IDENTIFIER, "a");
    try expectToken(&l, 1, .PLUS_SIGN, "+");
    try expectToken(&l, 2, .IDENTIFIER, "b");
    try expectToken(&l, 3, .NEGATION_OP, "-");
    try expectToken(&l, 4, .IDENTIFIER, "c");
    try expectToken(&l, 5, .ASTERISK, "*");
    try expectToken(&l, 6, .IDENTIFIER, "d");
    try expectToken(&l, 7, .FORWARD_SLASH, "/");
    try expectToken(&l, 8, .IDENTIFIER, "e");
    try expectToken(&l, 9, .PERCENT_SIGN, "%");
    try expectToken(&l, 10, .IDENTIFIER, "f");
}

test "lex logical and bitwise operators" {
    var l = makeLexer("a && b || c & d | e ^ f");
    defer l.tokens.deinit(std.testing.allocator);

    try l.tokenize();

    try expectToken(&l, 0, .IDENTIFIER, "a");
    try expectToken(&l, 1, .AMPERSANDS, "&&");
    try expectToken(&l, 2, .IDENTIFIER, "b");
    try expectToken(&l, 3, .TWO_VERTICAL_BARS, "||");
    try expectToken(&l, 4, .IDENTIFIER, "c");
    try expectToken(&l, 5, .BITWISE_AND, "&");
    try expectToken(&l, 6, .IDENTIFIER, "d");
    try expectToken(&l, 7, .BITWISE_OR, "|");
    try expectToken(&l, 8, .IDENTIFIER, "e");
    try expectToken(&l, 9, .BITWISE_XOR, "^");
    try expectToken(&l, 10, .IDENTIFIER, "f");
}

test "lex relational and shift operators" {
    var l = makeLexer("a < b <= c > d >= e << f >> g");
    defer l.tokens.deinit(std.testing.allocator);

    try l.tokenize();

    try expectToken(&l, 1, .LESS_THAN, "<");
    try expectToken(&l, 3, .LESS_THAN_OR_EQUAL, "<=");
    try expectToken(&l, 5, .GREATER_THAN, ">");
    try expectToken(&l, 7, .GREATER_THAN_OR_EQUAL, ">=");
    try expectToken(&l, 9, .BITWISE_LEFT_SHIFT, "<<");
    try expectToken(&l, 11, .BITWISE_RIGHT_SHIFT, ">>");
}

test "reject invalid character" {
    var l = makeLexer("@");
    defer l.tokens.deinit(std.testing.allocator);

    try std.testing.expectError(error.LexerInvalidCharacterInCode, l.tokenize());
}

test "reject increment and decrement" {
    {
        var l = makeLexer("x++");
        defer l.tokens.deinit(std.testing.allocator);
        try std.testing.expectError(error.LexerIncrementOpNotSupportedCurrently, l.tokenize());
    }

    {
        var l = makeLexer("x--");
        defer l.tokens.deinit(std.testing.allocator);
        try std.testing.expectError(error.LexerDecrementOpNotSupportedCurrently, l.tokenize());
    }
}
