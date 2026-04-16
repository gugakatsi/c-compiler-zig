const std = @import("std");
const testing = std.testing;

const lexer_mod = @import("./lexer.zig");
const tokens_mod = @import("./tokens.zig");

const Lexer = lexer_mod.Lexer;
const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

fn expectToken(token: Token, expected_type: TokenType, expected_word: []const u8) !void {
    try testing.expectEqual(expected_type, token.tokenType);
    try testing.expectEqualStrings(expected_word, token.word);
}

fn writeTempFile(
    tmp: *testing.TmpDir,
    sub_path: []const u8,
    contents: []const u8,
) ![]const u8 {
    try tmp.dir.writeFile(.{
        .sub_path = sub_path,
        .data = contents,
    });
    return try tmp.dir.realpathAlloc(testing.allocator, sub_path);
}

test "isAlpha" {
    try testing.expect(Lexer.isAlpha('a'));
    try testing.expect(Lexer.isAlpha('Z'));
    try testing.expect(Lexer.isAlpha('_'));

    try testing.expect(!Lexer.isAlpha('1'));
    try testing.expect(!Lexer.isAlpha(';'));
    try testing.expect(!Lexer.isAlpha(' '));
}

test "isDigit" {
    try testing.expect(Lexer.isDigit('0'));
    try testing.expect(Lexer.isDigit('9'));
    try testing.expect(Lexer.isDigit('5'));

    try testing.expect(!Lexer.isDigit('a'));
    try testing.expect(!Lexer.isDigit('_'));
    try testing.expect(!Lexer.isDigit(' '));
}

test "isAlphaNum" {
    try testing.expect(Lexer.isAlphaNum('a'));
    try testing.expect(Lexer.isAlphaNum('Z'));
    try testing.expect(Lexer.isAlphaNum('_'));
    try testing.expect(Lexer.isAlphaNum('7'));

    try testing.expect(!Lexer.isAlphaNum(';'));
    try testing.expect(!Lexer.isAlphaNum(' '));
}

test "peek, peekN, advance, skipWhiteSpace" {
    var lexer = Lexer{
        .allocator = testing.allocator,
        .inputFileName = "",
        .outputFileName = "",
        .inputContent = "   abc",
        .inputCursor = 0,
        .tokens = std.ArrayList(Token).empty,
        .tokenCursor = 0,
    };
    defer lexer.tokens.deinit(testing.allocator);

    try testing.expectEqual(@as(?u8, ' '), lexer.peek());
    try testing.expectEqual(@as(?u8, ' '), lexer.peekN(1));
    try testing.expectEqual(@as(?u8, 'a'), lexer.peekN(3));

    lexer.skipWhiteSpace();
    try testing.expectEqual(@as(usize, 3), lexer.inputCursor);
    try testing.expectEqual(@as(?u8, 'a'), lexer.peek());

    lexer.advance();
    try testing.expectEqual(@as(?u8, 'b'), lexer.peek());
}

test "identifierOrKeyword returns keyword tokens" {
    var lexer_int = Lexer{
        .allocator = testing.allocator,
        .inputFileName = "",
        .outputFileName = "",
        .inputContent = "int",
        .inputCursor = 0,
        .tokens = std.ArrayList(Token).empty,
        .tokenCursor = 0,
    };
    defer lexer_int.tokens.deinit(testing.allocator);

    try expectToken(lexer_int.identifierOrKeyword(), .INT_KEYW, "int");

    var lexer_void = Lexer{
        .allocator = testing.allocator,
        .inputFileName = "",
        .outputFileName = "",
        .inputContent = "void",
        .inputCursor = 0,
        .tokens = std.ArrayList(Token).empty,
        .tokenCursor = 0,
    };
    defer lexer_void.tokens.deinit(testing.allocator);

    try expectToken(lexer_void.identifierOrKeyword(), .VOID_KEYW, "void");

    var lexer_return = Lexer{
        .allocator = testing.allocator,
        .inputFileName = "",
        .outputFileName = "",
        .inputContent = "return",
        .inputCursor = 0,
        .tokens = std.ArrayList(Token).empty,
        .tokenCursor = 0,
    };
    defer lexer_return.tokens.deinit(testing.allocator);

    try expectToken(lexer_return.identifierOrKeyword(), .RETURN_KEYW, "return");
}

test "identifierOrKeyword returns identifier token" {
    var lexer = Lexer{
        .allocator = testing.allocator,
        .inputFileName = "",
        .outputFileName = "",
        .inputContent = "main123",
        .inputCursor = 0,
        .tokens = std.ArrayList(Token).empty,
        .tokenCursor = 0,
    };
    defer lexer.tokens.deinit(testing.allocator);

    try expectToken(lexer.identifierOrKeyword(), .IDENTIFIER, "main123");
}

test "constantNumber returns constant token" {
    var lexer = Lexer{
        .allocator = testing.allocator,
        .inputFileName = "",
        .outputFileName = "",
        .inputContent = "12345",
        .inputCursor = 0,
        .tokens = std.ArrayList(Token).empty,
        .tokenCursor = 0,
    };
    defer lexer.tokens.deinit(testing.allocator);

    try expectToken(try lexer.constantNumber(), .CONSTANT, "12345");
}

test "equalsFamily returns equals token" {
    var lexer = Lexer{
        .allocator = testing.allocator,
        .inputFileName = "",
        .outputFileName = "",
        .inputContent = "=",
        .inputCursor = 0,
        .tokens = std.ArrayList(Token).empty,
        .tokenCursor = 0,
    };
    defer lexer.tokens.deinit(testing.allocator);

    try expectToken(lexer.equalsFamily(), .EQUALS, "=");
}

test "equalsFamily returns logical equals token" {
    var lexer = Lexer{
        .allocator = testing.allocator,
        .inputFileName = "",
        .outputFileName = "",
        .inputContent = "==",
        .inputCursor = 0,
        .tokens = std.ArrayList(Token).empty,
        .tokenCursor = 0,
    };
    defer lexer.tokens.deinit(testing.allocator);

    try expectToken(lexer.equalsFamily(), .LOGICAL_EQUALS, "==");
}

test "tokenize simple function" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "simple.c",
        \\int main(void) {
        \\    return 2;
        \\}
    );
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.txt");
    defer lexer.deinit();

    try lexer.tokenize();

    // std.debug.print("TOKENS {any}", .{lexer.tokens});

    try testing.expectEqual(@as(usize, 10), lexer.tokens.items.len);

    try expectToken(lexer.tokens.items[0], .INT_KEYW, "int");
    try expectToken(lexer.tokens.items[1], .IDENTIFIER, "main");
    try expectToken(lexer.tokens.items[2], .OPEN_PARENTH, "(");
    try expectToken(lexer.tokens.items[3], .VOID_KEYW, "void");
    try expectToken(lexer.tokens.items[4], .CLOSE_PARENTH, ")");
    try expectToken(lexer.tokens.items[5], .OPEN_BRACE, "{");
    try expectToken(lexer.tokens.items[6], .RETURN_KEYW, "return");
    try expectToken(lexer.tokens.items[7], .CONSTANT, "2");
    try expectToken(lexer.tokens.items[8], .SEMICOLON, ";");
}

test "tokenize handles equals and logical equals" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "equals.c", "a = 1 == 1");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.txt");
    defer lexer.deinit();

    try lexer.tokenize();

    try testing.expectEqual(@as(usize, 5), lexer.tokens.items.len);

    try expectToken(lexer.tokens.items[0], .IDENTIFIER, "a");
    try expectToken(lexer.tokens.items[1], .EQUALS, "=");
    try expectToken(lexer.tokens.items[2], .CONSTANT, "1");
    try expectToken(lexer.tokens.items[3], .LOGICAL_EQUALS, "==");
    try expectToken(lexer.tokens.items[4], .CONSTANT, "1");
}

test "nextToken walks token stream and returns null at end" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "next.c", "int x");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.txt");
    defer lexer.deinit();

    try lexer.tokenize();

    const t1 = lexer.nextToken() orelse return error.ExpectedToken;
    const t2 = lexer.nextToken() orelse return error.ExpectedToken;
    const t3 = lexer.nextToken();

    try expectToken(t1, .INT_KEYW, "int");
    try expectToken(t2, .IDENTIFIER, "x");
    try testing.expect(t3 == null);
}

test "tokenize invalid character returns error" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "bad.c", "@");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.txt");
    defer lexer.deinit();

    try testing.expectError(error.LexerInvalidCharacterInCode, lexer.tokenize());
}

test "A single backslash is not a valid token" {
    var lexer = Lexer{
        .allocator = testing.allocator,
        .inputFileName = "",
        .outputFileName = "",
        .inputContent = "\\",
        .inputCursor = 0,
        .tokens = std.ArrayList(Token).empty,
        .tokenCursor = 0,
    };
    defer lexer.tokens.deinit(testing.allocator);

    try testing.expect(lexer.tokens.items.len == 0);
}

test "invalid simple function" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "simple.c",
        \\int main(void) {
        \\    return 0@1;
        \\}
    );
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.txt");
    defer lexer.deinit();

    // std.debug.print("TOKENS {any}", .{lexer.tokens});

    try testing.expectError(error.LexerInvalidCharacterInCode, lexer.tokenize());
}

test "A backtick is not a valid token" {
    var lexer = Lexer{
        .allocator = testing.allocator,
        .inputFileName = "",
        .outputFileName = "",
        .inputContent = "`",
        .inputCursor = 0,
        .tokens = std.ArrayList(Token).empty,
        .tokenCursor = 0,
    };
    defer lexer.tokens.deinit(testing.allocator);

    try testing.expect(lexer.tokens.items.len == 0);
}

test "invalid simple function return identifier" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "simple.c",
        \\int main(void) {
        \\    return 1foo;
        \\}
    );
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.txt");
    defer lexer.deinit();

    try testing.expectError(error.LexerInvalidConstant, lexer.tokenize());
}

test "invalid simple function return identifier2" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "simple.c",
        \\int main(void) {
        \\    return @b;
        \\}
    );
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.txt");
    defer lexer.deinit();

    try testing.expectError(error.LexerInvalidCharacterInCode, lexer.tokenize());
}
