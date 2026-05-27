// Logical and relations ops
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");

const Lexer = CompilerCore.lexer.Lexer;
const tokens_mod = CompilerCore.tokens;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

fn writeTempFile(
    tmp: *testing.TmpDir,
    name: []const u8,
    content: []const u8,
) ![]u8 {
    try tmp.dir.writeFile(.{
        .sub_path = name,
        .data = content,
    });

    return try tmp.dir.realpathAlloc(testing.allocator, name);
}

fn lex(content: []const u8) !Lexer {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "input.c", content);
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    try lexer.tokenize();

    return lexer;
}

fn expectTok(tok: Token, ty: TokenType, word: []const u8) !void {
    try testing.expectEqual(ty, tok.tokenType);
    try testing.expectEqualStrings(word, tok.word);
}

test "lexer tokenizes logical not and not equals" {
    var lexer = try lex("!x != y");
    defer lexer.deinit();

    try expectTok(lexer.tokens.items[0], .EXCLAMATION_POINT, "!");
    try expectTok(lexer.tokens.items[1], .IDENTIFIER, "x");
    try expectTok(lexer.tokens.items[2], .NOT_EQUALS, "!=");
    try expectTok(lexer.tokens.items[3], .IDENTIFIER, "y");
}

test "lexer tokenizes logical and bitwise and" {
    var lexer = try lex("a && b & c");
    defer lexer.deinit();

    try expectTok(lexer.tokens.items[0], .IDENTIFIER, "a");
    try expectTok(lexer.tokens.items[1], .AMPERSANDS, "&&");
    try expectTok(lexer.tokens.items[2], .IDENTIFIER, "b");
    try expectTok(lexer.tokens.items[3], .BITWISE_AND, "&");
    try expectTok(lexer.tokens.items[4], .IDENTIFIER, "c");
}

test "lexer tokenizes logical or and bitwise or" {
    var lexer = try lex("a || b | c");
    defer lexer.deinit();

    try expectTok(lexer.tokens.items[0], .IDENTIFIER, "a");
    try expectTok(lexer.tokens.items[1], .TWO_VERTICAL_BARS, "||");
    try expectTok(lexer.tokens.items[2], .IDENTIFIER, "b");
    try expectTok(lexer.tokens.items[3], .BITWISE_OR, "|");
    try expectTok(lexer.tokens.items[4], .IDENTIFIER, "c");
}

test "lexer tokenizes greater family" {
    var lexer = try lex("a > b >= c >> d");
    defer lexer.deinit();

    try expectTok(lexer.tokens.items[1], .GREATER_THAN, ">");
    try expectTok(lexer.tokens.items[3], .GREATER_THAN_OR_EQUAL, ">=");
    try expectTok(lexer.tokens.items[5], .BITWISE_RIGHT_SHIFT, ">>");
}

test "lexer tokenizes less family" {
    var lexer = try lex("a < b <= c << d");
    defer lexer.deinit();

    try expectTok(lexer.tokens.items[1], .LESS_THAN, "<");
    try expectTok(lexer.tokens.items[3], .LESS_THAN_OR_EQUAL, "<=");
    try expectTok(lexer.tokens.items[5], .BITWISE_LEFT_SHIFT, "<<");
}

test "lexer tokenizes bitwise xor" {
    var lexer = try lex("a ^ b");
    defer lexer.deinit();

    try expectTok(lexer.tokens.items[0], .IDENTIFIER, "a");
    try expectTok(lexer.tokens.items[1], .BITWISE_XOR, "^");
    try expectTok(lexer.tokens.items[2], .IDENTIFIER, "b");
}

test "lexer tokenizes mixed logical relational expression" {
    var lexer = try lex("return !(1 < 2) || 3 >= 4 && 5 != 6;");
    defer lexer.deinit();

    const expected = [_]struct { ty: TokenType, word: []const u8 }{
        .{ .ty = .RETURN_KEYW, .word = "return" },
        .{ .ty = .EXCLAMATION_POINT, .word = "!" },
        .{ .ty = .OPEN_PARENTH, .word = "(" },
        .{ .ty = .CONSTANT, .word = "1" },
        .{ .ty = .LESS_THAN, .word = "<" },
        .{ .ty = .CONSTANT, .word = "2" },
        .{ .ty = .CLOSE_PARENTH, .word = ")" },
        .{ .ty = .TWO_VERTICAL_BARS, .word = "||" },
        .{ .ty = .CONSTANT, .word = "3" },
        .{ .ty = .GREATER_THAN_OR_EQUAL, .word = ">=" },
        .{ .ty = .CONSTANT, .word = "4" },
        .{ .ty = .AMPERSANDS, .word = "&&" },
        .{ .ty = .CONSTANT, .word = "5" },
        .{ .ty = .NOT_EQUALS, .word = "!=" },
        .{ .ty = .CONSTANT, .word = "6" },
        .{ .ty = .SEMICOLON, .word = ";" },
    };

    try testing.expectEqual(expected.len, lexer.tokens.items.len);

    for (expected, 0..) |e, i| {
        try expectTok(lexer.tokens.items[i], e.ty, e.word);
    }
}
