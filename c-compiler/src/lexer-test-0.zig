const std = @import("std");
const testing = std.testing;

const lexer_mod = @import("./lexer.zig");
const tokens_mod = @import("./tokens.zig");

const Lexer = lexer_mod.Lexer;
const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

fn writeTempFile(
    tmp: *testing.TmpDir,
    name: []const u8,
    content: []const u8,
) ![]const u8 {
    try tmp.dir.writeFile(.{
        .sub_path = name,
        .data = content,
    });

    return try tmp.dir.realpathAlloc(testing.allocator, name);
}

fn expectToken(token: Token, token_type: TokenType, word: []const u8) !void {
    try testing.expectEqual(token_type, token.tokenType);
    try testing.expectEqualStrings(word, token.word);
}

test "lexer tokenizes simple function" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(
        &tmp,
        "main.c",
        "int main(void) { return 2; }",
    );
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    defer lexer.deinit();

    try lexer.tokenize();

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
    try expectToken(lexer.tokens.items[9], .CLOSE_BRACE, "}");
}

test "lexer skips whitespace" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(
        &tmp,
        "space.c",
        "  int\tmain \n ( void ) \r { return 7 ; } ",
    );
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    defer lexer.deinit();

    try lexer.tokenize();

    try testing.expectEqual(@as(usize, 10), lexer.tokens.items.len);
    try expectToken(lexer.tokens.items[0], .INT_KEYW, "int");
    try expectToken(lexer.tokens.items[7], .CONSTANT, "7");
}

test "lexer tokenizes equals and logical equals" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "eq.c", "a = 1 == 1");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    defer lexer.deinit();

    try lexer.tokenize();

    try testing.expectEqual(@as(usize, 5), lexer.tokens.items.len);

    try expectToken(lexer.tokens.items[0], .IDENTIFIER, "a");
    try expectToken(lexer.tokens.items[1], .EQUALS, "=");
    try expectToken(lexer.tokens.items[2], .CONSTANT, "1");
    try expectToken(lexer.tokens.items[3], .LOGICAL_EQUALS, "==");
    try expectToken(lexer.tokens.items[4], .CONSTANT, "1");
}

test "lexer tokenizes unary complement" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "comp.c", "return ~5;");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    defer lexer.deinit();

    try lexer.tokenize();

    try testing.expectEqual(@as(usize, 4), lexer.tokens.items.len);
    try expectToken(lexer.tokens.items[0], .RETURN_KEYW, "return");
    try expectToken(lexer.tokens.items[1], .COMPLEMENT_OP, "~");
    try expectToken(lexer.tokens.items[2], .CONSTANT, "5");
    try expectToken(lexer.tokens.items[3], .SEMICOLON, ";");
}

test "lexer tokenizes unary negation" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "neg.c", "return -5;");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    defer lexer.deinit();

    try lexer.tokenize();

    try testing.expectEqual(@as(usize, 4), lexer.tokens.items.len);
    try expectToken(lexer.tokens.items[0], .RETURN_KEYW, "return");
    try expectToken(lexer.tokens.items[1], .NEGATION_OP, "-");
    try expectToken(lexer.tokens.items[2], .CONSTANT, "5");
    try expectToken(lexer.tokens.items[3], .SEMICOLON, ";");
}

test "lexer rejects decrement operator" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "dec.c", "return --5;");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    defer lexer.deinit();

    try testing.expectError(
        error.LexerDecrementOpNotSupportedCurrently,
        lexer.tokenize(),
    );
}

test "lexer rejects invalid character" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "bad.c", "@");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    defer lexer.deinit();

    try testing.expectError(error.LexerInvalidCharacterInCode, lexer.tokenize());
}

test "lexer rejects invalid constant with trailing identifier" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "bad_const.c", "123abc");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    defer lexer.deinit();

    try testing.expectError(error.LexerInvalidConstant, lexer.tokenize());
}

test "nextToken walks token stream" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();

    const path = try writeTempFile(&tmp, "tiny.c", "int x");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, path, "out.s");
    defer lexer.deinit();

    try lexer.tokenize();

    const t1 = lexer.nextToken() orelse return error.ExpectedToken;
    const t2 = lexer.nextToken() orelse return error.ExpectedToken;
    const t3 = lexer.nextToken();

    try expectToken(t1, .INT_KEYW, "int");
    try expectToken(t2, .IDENTIFIER, "x");
    try testing.expect(t3 == null);
}
