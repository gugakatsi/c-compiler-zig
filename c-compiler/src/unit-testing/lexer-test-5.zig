// ch8 loops
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");

const Lexer = CompilerCore.lexer.Lexer;
const tokens_mod = CompilerCore.tokens;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

fn writeTempFile(contents: []const u8) ![]const u8 {
    const path = "tmp_lexer_test.c";
    try std.fs.cwd().writeFile(.{ .sub_path = path, .data = contents });
    return path;
}

fn expectTokenTypes(lexer: *Lexer, expected: []const TokenType) !void {
    try std.testing.expectEqual(expected.len, lexer.tokens.items.len);

    for (expected, 0..) |expected_type, i| {
        try std.testing.expectEqual(expected_type, lexer.tokens.items[i].tokenType);
    }
}

test "lex loop keywords" {
    const path = try writeTempFile("while do for break continue");
    defer std.fs.cwd().deleteFile(path) catch {};

    var lexer = try Lexer.init(std.testing.allocator, path, "out");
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
    const path = try writeTempFile(
        \\int main(void) {
        \\  int x = 0;
        \\  while (x < 10) {
        \\    x = x + 1;
        \\  }
        \\  return x;
        \\}
    );
    defer std.fs.cwd().deleteFile(path) catch {};

    var lexer = try Lexer.init(std.testing.allocator, path, "out");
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
    const path = try writeTempFile(
        \\int main(void) {
        \\  for (int i = 0; i < 3; i = i + 1)
        \\    continue;
        \\  return 0;
        \\}
    );
    defer std.fs.cwd().deleteFile(path) catch {};

    var lexer = try Lexer.init(std.testing.allocator, path, "out");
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
    const path = try writeTempFile(
        \\int main(void) {
        \\  do {
        \\    break;
        \\  } while (1);
        \\}
    );
    defer std.fs.cwd().deleteFile(path) catch {};

    var lexer = try Lexer.init(std.testing.allocator, path, "out");
    defer lexer.deinit();

    try lexer.tokenize();

    try expectTokenTypes(&lexer, &[_]TokenType{
        .INT_KEYW,     .IDENTIFIER, .OPEN_PARENTH,  .VOID_KEYW, .CLOSE_PARENTH, .OPEN_BRACE,
        .DO_KEYW,      .OPEN_BRACE, .BREAK_KEYW,    .SEMICOLON, .CLOSE_BRACE,   .WHILE_KEYW,
        .OPEN_PARENTH, .CONSTANT,   .CLOSE_PARENTH, .SEMICOLON, .CLOSE_BRACE,
    });
}

test "lex ternary tokens" {
    const path = try writeTempFile("return x ? 1 : 2;");
    defer std.fs.cwd().deleteFile(path) catch {};

    var lexer = try Lexer.init(std.testing.allocator, path, "out");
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
        const path = try writeTempFile("x++;");
        defer std.fs.cwd().deleteFile(path) catch {};

        var lexer = try Lexer.init(std.testing.allocator, path, "out");
        defer lexer.deinit();

        try std.testing.expectError(error.LexerIncrementOpNotSupportedCurrently, lexer.tokenize());
    }

    {
        const path = try writeTempFile("x--;");
        defer std.fs.cwd().deleteFile(path) catch {};

        var lexer = try Lexer.init(std.testing.allocator, path, "out");
        defer lexer.deinit();

        try std.testing.expectError(error.LexerDecrementOpNotSupportedCurrently, lexer.tokenize());
    }
}
