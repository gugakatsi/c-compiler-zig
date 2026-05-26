// Binary ops test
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

test "lexer tokenizes minimal valid function" {
    var lexer = try lex("int main(void) { return 2; }");
    defer lexer.deinit();

    const expected = [_]struct { ty: TokenType, word: []const u8 }{
        .{ .ty = .INT_KEYW, .word = "int" },
        .{ .ty = .IDENTIFIER, .word = "main" },
        .{ .ty = .OPEN_PARENTH, .word = "(" },
        .{ .ty = .VOID_KEYW, .word = "void" },
        .{ .ty = .CLOSE_PARENTH, .word = ")" },
        .{ .ty = .OPEN_BRACE, .word = "{" },
        .{ .ty = .RETURN_KEYW, .word = "return" },
        .{ .ty = .CONSTANT, .word = "2" },
        .{ .ty = .SEMICOLON, .word = ";" },
        .{ .ty = .CLOSE_BRACE, .word = "}" },
    };

    try testing.expectEqual(expected.len, lexer.tokens.items.len);

    for (expected, 0..) |e, i| {
        try expectTok(lexer.tokens.items[i], e.ty, e.word);
    }
}

test "lexer skips spaces tabs newlines and carriage returns" {
    var lexer = try lex(" \t\n\r int \n main \t ( void ) \r { return 7 ; } ");
    defer lexer.deinit();

    try testing.expectEqual(@as(usize, 10), lexer.tokens.items.len);
    try expectTok(lexer.tokens.items[0], .INT_KEYW, "int");
    try expectTok(lexer.tokens.items[1], .IDENTIFIER, "main");
    try expectTok(lexer.tokens.items[7], .CONSTANT, "7");
}

test "lexer tokenizes identifiers with underscores and digits" {
    var lexer = try lex("int main_123(void) { return abc_9; }");
    defer lexer.deinit();

    try expectTok(lexer.tokens.items[1], .IDENTIFIER, "main_123");
    try expectTok(lexer.tokens.items[7], .IDENTIFIER, "abc_9");
}

test "lexer tokenizes all single char punctuation" {
    var lexer = try lex("();{}");
    defer lexer.deinit();

    try testing.expectEqual(@as(usize, 5), lexer.tokens.items.len);
    try expectTok(lexer.tokens.items[0], .OPEN_PARENTH, "(");
    try expectTok(lexer.tokens.items[1], .CLOSE_PARENTH, ")");
    try expectTok(lexer.tokens.items[2], .SEMICOLON, ";");
    try expectTok(lexer.tokens.items[3], .OPEN_BRACE, "{");
    try expectTok(lexer.tokens.items[4], .CLOSE_BRACE, "}");
}

test "lexer tokenizes assignment and logical equals" {
    var lexer = try lex("a = b == c");
    defer lexer.deinit();

    try testing.expectEqual(@as(usize, 5), lexer.tokens.items.len);
    try expectTok(lexer.tokens.items[0], .IDENTIFIER, "a");
    try expectTok(lexer.tokens.items[1], .EQUALS, "=");
    try expectTok(lexer.tokens.items[2], .IDENTIFIER, "b");
    try expectTok(lexer.tokens.items[3], .LOGICAL_EQUALS, "==");
    try expectTok(lexer.tokens.items[4], .IDENTIFIER, "c");
}

test "lexer tokenizes unary operators" {
    var lexer = try lex("return -~5;");
    defer lexer.deinit();

    try expectTok(lexer.tokens.items[0], .RETURN_KEYW, "return");
    try expectTok(lexer.tokens.items[1], .NEGATION_OP, "-");
    try expectTok(lexer.tokens.items[2], .COMPLEMENT_OP, "~");
    try expectTok(lexer.tokens.items[3], .CONSTANT, "5");
    try expectTok(lexer.tokens.items[4], .SEMICOLON, ";");
}

test "lexer tokenizes binary arithmetic operators" {
    var lexer = try lex("return 10 + 2 - 3 * 4 / 5 % 6;");
    defer lexer.deinit();

    try expectTok(lexer.tokens.items[2], .PLUS_SIGN, "+");
    try expectTok(lexer.tokens.items[4], .NEGATION_OP, "-");
    try expectTok(lexer.tokens.items[6], .ASTERISK, "*");
    try expectTok(lexer.tokens.items[8], .FORWARD_SLASH, "/");
    try expectTok(lexer.tokens.items[10], .PERCENT_SIGN, "%");
}

test "lexer rejects increment operator" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "bad.c", "++");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    defer lexer.deinit();

    try testing.expectError(
        error.LexerIncrementOpNotSupportedCurrently,
        lexer.tokenize(),
    );
}

test "lexer rejects decrement operator" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "bad.c", "--");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    defer lexer.deinit();

    try testing.expectError(
        error.LexerDecrementOpNotSupportedCurrently,
        lexer.tokenize(),
    );
}

// test "lexer rejects invalid character" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     const path = try writeTempFile(&tmp, "bad.c", "int main@");
//     defer testing.allocator.free(path);

//     var lexer = try Lexer.init(testing.allocator, path, "out.s");
//     defer lexer.deinit();

//     try testing.expectError(error.LexerInvalidCharacterInCode, lexer.tokenize());
// }

// test "lexer rejects invalid constant followed by identifier" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     const path = try writeTempFile(&tmp, "bad.c", "123abc");
//     defer testing.allocator.free(path);

//     var lexer = try Lexer.init(testing.allocator, path, "out.s");
//     defer lexer.deinit();

//     try testing.expectError(error.LexerInvalidConstant, lexer.tokenize());
// }

// test "lexer rejects invalid constant ending with one alpha char" {
//     var tmp = testing.tmpDir(.{});
//     defer tmp.cleanup();

//     const path = try writeTempFile(&tmp, "bad.c", "123a");
//     defer testing.allocator.free(path);

//     var lexer = try Lexer.init(testing.allocator, path, "out.s");
//     defer lexer.deinit();

//     try testing.expectError(error.LexerInvalidConstant, lexer.tokenize());
// }

// test "nextToken returns tokens sequentially then null" {
//     var lexer = try lex("int x");
//     defer lexer.deinit();

//     const t1 = lexer.nextToken() orelse return error.ExpectedToken;
//     const t2 = lexer.nextToken() orelse return error.ExpectedToken;

//     try expectTok(t1, .INT_KEYW, "int");
//     try expectTok(t2, .IDENTIFIER, "x");
//     try testing.expect(lexer.nextToken() == null);
// }

// test "reset clears token list and cursors" {
//     var lexer = try lex("int main");
//     defer lexer.deinit();

//     try testing.expect(lexer.tokens.items.len > 0);

//     lexer.reset();

//     try testing.expectEqual(@as(usize, 0), lexer.inputCursor);
//     try testing.expectEqual(@as(usize, 0), lexer.tokenCursor);
//     try testing.expectEqual(@as(usize, 0), lexer.tokens.items.len);
// }
