// Chapter 11: signed long literals, keywords and regression tests.
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");

const Lexer = CompilerCore.lexer.Lexer;
const tokens_mod = CompilerCore.tokens;

const TokenType = tokens_mod.TOKENS;

fn writeTempFile(tmp: *testing.TmpDir, contents: []const u8) ![:0]u8 {
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "input.c", .data = contents });
    return tmp.dir.realPathFileAlloc(testing.io, "input.c", testing.allocator);
}

fn expectTokenTypes(lexer: *Lexer, expected: []const TokenType) !void {
    try std.testing.expectEqual(expected.len, lexer.tokens.items.len);

    for (expected, 0..) |expected_type, i| {
        try std.testing.expectEqual(expected_type, lexer.tokens.items[i].tokenType);
    }
}

test "lex loop keywords" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const path = try writeTempFile(&tmp, "while do for break continue");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, testing.io, path, "out");
    defer lexer.deinit();

    try lexer.tokenize();

    try expectTokenTypes(&lexer, &[_]TokenType{
        .WHILE_KEYW,
        .DO_KEYW,
        .FOR_KEYW,
        .BREAK_KEYW,
        .CONTINUE_KEYW,
    });
}

test "lex simple while loop" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const path = try writeTempFile(&tmp,
        \\int main(void) {
        \\  int x = 0;
        \\  while (x < 10) {
        \\    x = x + 1;
        \\  }
        \\  return x;
        \\}
    );
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, testing.io, path, "out");
    defer lexer.deinit();

    try lexer.tokenize();

    try expectTokenTypes(&lexer, &[_]TokenType{
        .INT_KEYW,     .IDENTIFIER,  .OPEN_PARENTH, .VOID_KEYW, .CLOSE_PARENTH, .OPEN_BRACE,
        .INT_KEYW,     .IDENTIFIER,  .EQUALS,       .CONSTANT,  .SEMICOLON,     .WHILE_KEYW,
        .OPEN_PARENTH, .IDENTIFIER,  .LESS_THAN,    .CONSTANT,  .CLOSE_PARENTH, .OPEN_BRACE,
        .IDENTIFIER,   .EQUALS,      .IDENTIFIER,   .PLUS_SIGN, .CONSTANT,      .SEMICOLON,
        .CLOSE_BRACE,  .RETURN_KEYW, .IDENTIFIER,   .SEMICOLON, .CLOSE_BRACE,
    });
}

test "lex for loop" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const path = try writeTempFile(&tmp,
        \\int main(void) {
        \\  for (int i = 0; i < 3; i = i + 1)
        \\    continue;
        \\  return 0;
        \\}
    );
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, testing.io, path, "out");
    defer lexer.deinit();

    try lexer.tokenize();

    try expectTokenTypes(&lexer, &[_]TokenType{
        .INT_KEYW,  .IDENTIFIER,   .OPEN_PARENTH, .VOID_KEYW,  .CLOSE_PARENTH, .OPEN_BRACE,
        .FOR_KEYW,  .OPEN_PARENTH, .INT_KEYW,     .IDENTIFIER, .EQUALS,        .CONSTANT,
        .SEMICOLON, .IDENTIFIER,   .LESS_THAN,    .CONSTANT,   .SEMICOLON,     .IDENTIFIER,
        .EQUALS,    .IDENTIFIER,   .PLUS_SIGN,    .CONSTANT,   .CLOSE_PARENTH, .CONTINUE_KEYW,
        .SEMICOLON, .RETURN_KEYW,  .CONSTANT,     .SEMICOLON,  .CLOSE_BRACE,
    });
}

test "lex do while with break" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const path = try writeTempFile(&tmp,
        \\int main(void) {
        \\  do {
        \\    break;
        \\  } while (1);
        \\}
    );
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, testing.io, path, "out");
    defer lexer.deinit();

    try lexer.tokenize();

    try expectTokenTypes(&lexer, &[_]TokenType{
        .INT_KEYW,     .IDENTIFIER, .OPEN_PARENTH,  .VOID_KEYW, .CLOSE_PARENTH, .OPEN_BRACE,
        .DO_KEYW,      .OPEN_BRACE, .BREAK_KEYW,    .SEMICOLON, .CLOSE_BRACE,   .WHILE_KEYW,
        .OPEN_PARENTH, .CONSTANT,   .CLOSE_PARENTH, .SEMICOLON, .CLOSE_BRACE,
    });
}

test "lex ternary tokens" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const path = try writeTempFile(&tmp, "return x ? 1 : 2;");
    defer testing.allocator.free(path);

    var lexer = try Lexer.init(testing.allocator, testing.io, path, "out");
    defer lexer.deinit();

    try lexer.tokenize();

    try expectTokenTypes(&lexer, &[_]TokenType{
        .RETURN_KEYW,
        .IDENTIFIER,
        .QUESTION_MARK,
        .CONSTANT,
        .COLON,
        .CONSTANT,
        .SEMICOLON,
    });
}

test "reject increment and decrement" {
    {
        var tmp = testing.tmpDir(.{});
        defer tmp.cleanup();
        const path = try writeTempFile(&tmp, "x++;");
        defer testing.allocator.free(path);

        var lexer = try Lexer.init(testing.allocator, testing.io, path, "out");
        defer lexer.deinit();

        try std.testing.expectError(error.LexerIncrementOpNotSupportedCurrently, lexer.tokenize());
    }

    {
        var tmp = testing.tmpDir(.{});
        defer tmp.cleanup();
        const path = try writeTempFile(&tmp, "x--;");
        defer testing.allocator.free(path);

        var lexer = try Lexer.init(testing.allocator, testing.io, path, "out");
        defer lexer.deinit();

        try std.testing.expectError(error.LexerDecrementOpNotSupportedCurrently, lexer.tokenize());
    }
}

// Check the exact spelling too: the parser needs the suffix to choose the type.
fn expectLex(source: []const u8, types: []const TokenType, words: []const []const u8) !void {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const path = try writeTempFile(&tmp, source);
    defer testing.allocator.free(path);
    var lexer = try Lexer.init(testing.allocator, testing.io, path, "out.s");
    defer lexer.deinit();
    try lexer.tokenize();
    try expectTokenTypes(&lexer, types);
    try testing.expectEqual(types.len, words.len);
    for (words) |word| {
        const token = lexer.nextToken() orelse return error.MissingToken;
        try testing.expectEqualStrings(word, token.word);
    }
    try testing.expect(lexer.nextToken() == null);
}

fn rejectConstant(source: []const u8) !void {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const path = try writeTempFile(&tmp, source);
    defer testing.allocator.free(path);
    var lexer = try Lexer.init(testing.allocator, testing.io, path, "out.s");
    defer lexer.deinit();
    try testing.expectError(error.LexerInvalidConstant, lexer.tokenize());
}

test "long is a keyword only as a complete lowercase word" {
    try expectLex("long longer long2 _long LONG Long l L", &.{ .LONG_KEYW, .IDENTIFIER, .IDENTIFIER, .IDENTIFIER, .IDENTIFIER, .IDENTIFIER, .IDENTIFIER, .IDENTIFIER }, &.{ "long", "longer", "long2", "_long", "LONG", "Long", "l", "L" });
}

test "uppercase suffix at EOF" {
    try expectLex("42L", &.{.CONSTANT}, &.{"42L"});
}

test "lowercase suffix at EOF" {
    try expectLex("0l", &.{.CONSTANT}, &.{"0l"});
}

test "preserve decimal boundary spellings" {
    try expectLex("2147483647 2147483648 5000000000 9223372036854775807L", &.{ .CONSTANT, .CONSTANT, .CONSTANT, .CONSTANT }, &.{ "2147483647", "2147483648", "5000000000", "9223372036854775807L" });
}

test "range checking belongs to the parser" {
    try expectLex("9223372036854775808L", &.{.CONSTANT}, &.{"9223372036854775808L"});
}

test "negative sign remains a separate token" {
    try expectLex("-7L", &.{ .NEGATION_OP, .CONSTANT }, &.{ "-", "7L" });
}

test "no whitespace after bare constant" {
    try expectLex("1+x", &.{ .CONSTANT, .PLUS_SIGN, .IDENTIFIER }, &.{ "1", "+", "x" });
}

test "no whitespace after suffixed constant" {
    try expectLex("2L*x+3l", &.{ .CONSTANT, .ASTERISK, .IDENTIFIER, .PLUS_SIGN, .CONSTANT }, &.{ "2L", "*", "x", "+", "3l" });
}

test "static long definition" {
    try expectLex("static long n=5000000000L;", &.{ .STATIC_KEYW, .LONG_KEYW, .IDENTIFIER, .EQUALS, .CONSTANT, .SEMICOLON }, &.{ "static", "long", "n", "=", "5000000000L", ";" });
}

test "extern and reversed type order" {
    try expectLex("extern int long x;", &.{ .EXTERN_KEYW, .INT_KEYW, .LONG_KEYW, .IDENTIFIER, .SEMICOLON }, &.{ "extern", "int", "long", "x", ";" });
}

test "cast expression" {
    try expectLex("return (long)x+1L;", &.{ .RETURN_KEYW, .OPEN_PARENTH, .LONG_KEYW, .CLOSE_PARENTH, .IDENTIFIER, .PLUS_SIGN, .CONSTANT, .SEMICOLON }, &.{ "return", "(", "long", ")", "x", "+", "1L", ";" });
}

test "function signature and return" {
    try expectLex("long f(int x,long y){return y;}", &.{ .LONG_KEYW, .IDENTIFIER, .OPEN_PARENTH, .INT_KEYW, .IDENTIFIER, .COMMA, .LONG_KEYW, .IDENTIFIER, .CLOSE_PARENTH, .OPEN_BRACE, .RETURN_KEYW, .IDENTIFIER, .SEMICOLON, .CLOSE_BRACE }, &.{ "long", "f", "(", "int", "x", ",", "long", "y", ")", "{", "return", "y", ";", "}" });
}

test "mixed argument list" {
    try expectLex("f(1,2L,3l);", &.{ .IDENTIFIER, .OPEN_PARENTH, .CONSTANT, .COMMA, .CONSTANT, .COMMA, .CONSTANT, .CLOSE_PARENTH, .SEMICOLON }, &.{ "f", "(", "1", ",", "2L", ",", "3l", ")", ";" });
}

test "conditional expression" {
    try expectLex("x?1L:0", &.{ .IDENTIFIER, .QUESTION_MARK, .CONSTANT, .COLON, .CONSTANT }, &.{ "x", "?", "1L", ":", "0" });
}

test "empty input" {
    try expectLex("", &.{}, &.{});
}

test "Chapter 11 rejects 1x" {
    try rejectConstant("1x");
}

test "Chapter 11 rejects 12abc" {
    try rejectConstant("12abc");
}

test "Chapter 11 rejects 1_" {
    try rejectConstant("1_");
}

test "Chapter 11 rejects 3LL" {
    try rejectConstant("3LL");
}

test "Chapter 11 rejects 3ll" {
    try rejectConstant("3ll");
}

test "Chapter 11 rejects 4l2" {
    try rejectConstant("4l2");
}

test "Chapter 11 rejects 5Lfoo" {
    try rejectConstant("5Lfoo");
}

test "Chapter 11 rejects 7L_" {
    try rejectConstant("7L_");
}

test "Chapter 11 rejects 9U" {
    try rejectConstant("9U");
}

test "Chapter 11 rejects 10UL" {
    try rejectConstant("10UL");
}

test "retokenizing resets both the buffer and nextToken cursor" {
    var tmp = testing.tmpDir(.{});
    defer tmp.cleanup();
    const path = try writeTempFile(&tmp, "long x=1L;");
    defer testing.allocator.free(path);
    var lexer = try Lexer.init(testing.allocator, testing.io, path, "out.s");
    defer lexer.deinit();
    for (0..2) |_| {
        try lexer.tokenize();
        try expectTokenTypes(&lexer, &.{ .LONG_KEYW, .IDENTIFIER, .EQUALS, .CONSTANT, .SEMICOLON });
        try testing.expectEqual(TokenType.LONG_KEYW, (lexer.nextToken() orelse return error.MissingToken).tokenType);
    }
}
