// ch7 comp statements
const std = @import("std");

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

test "parse compound statement with two items" {
    const tokens = [_]Token{
        tok(.OPEN_BRACE, "{"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "x"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),
        tok(.RETURN_KEYW, "return"),
        tok(.IDENTIFIER, "x"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .Compound => |compound| {
            const block = parser.ast.getBlock(compound.block).?;
            try std.testing.expectEqual(@as(usize, 2), block.items.len);

            switch (block.items[0]) {
                .declaration => |decl| {
                    try std.testing.expectEqualStrings("x", decl.identifier);
                    try std.testing.expect(decl.init != null);
                },
                else => return error.ExpectedDeclaration,
            }

            switch (block.items[1]) {
                .statement => |inner_stmt| switch (inner_stmt) {
                    .Return => {},
                    else => return error.ExpectedReturn,
                },
                else => return error.ExpectedStatement,
            }
        },
        else => return error.ExpectedCompound,
    }
}

test "parse if with compound then body" {
    const tokens = [_]Token{
        tok(.IF_KEYW, "if"),
        tok(.OPEN_PARENTH, "("),
        tok(.IDENTIFIER, "x"),
        tok(.CLOSE_PARENTH, ")"),

        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .If => |if_stmt| {
            const then_stmt = parser.ast.getStmnt(if_stmt.thenStatement).?;

            switch (then_stmt) {
                .Compound => |compound| {
                    const block = parser.ast.getBlock(compound.block).?;
                    try std.testing.expectEqual(@as(usize, 1), block.items.len);
                },
                else => return error.ExpectedCompoundThen,
            }

            try std.testing.expect(if_stmt.elseStatement == null);
        },
        else => return error.ExpectedIf,
    }
}

test "parse if else with compound bodies" {
    const tokens = [_]Token{
        tok(.IF_KEYW, "if"),
        tok(.OPEN_PARENTH, "("),
        tok(.IDENTIFIER, "x"),
        tok(.CLOSE_PARENTH, ")"),

        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),

        tok(.ELSE_KEYW, "else"),

        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "2"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .If => |if_stmt| {
            try std.testing.expect(if_stmt.elseStatement != null);

            const then_stmt = parser.ast.getStmnt(if_stmt.thenStatement).?;
            const else_stmt = parser.ast.getStmnt(if_stmt.elseStatement.?).?;

            switch (then_stmt) {
                .Compound => {},
                else => return error.ExpectedThenCompound,
            }

            switch (else_stmt) {
                .Compound => {},
                else => return error.ExpectedElseCompound,
            }
        },
        else => return error.ExpectedIfElse,
    }
}

test "parse nested compound block" {
    const tokens = [_]Token{
        tok(.OPEN_BRACE, "{"),

        tok(.OPEN_BRACE, "{"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "x"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),

        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "2"),
        tok(.SEMICOLON, ";"),

        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .Compound => |outer| {
            const outer_block = parser.ast.getBlock(outer.block).?;
            try std.testing.expectEqual(@as(usize, 2), outer_block.items.len);

            switch (outer_block.items[0]) {
                .statement => |inner_stmt| switch (inner_stmt) {
                    .Compound => {},
                    else => return error.ExpectedInnerCompound,
                },
                else => return error.ExpectedStatementItem,
            }
        },
        else => return error.ExpectedOuterCompound,
    }
}

test "parse function with compound statement in body" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),

        tok(.OPEN_BRACE, "{"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "x"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),

        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "0"),
        tok(.SEMICOLON, ";"),

        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    try parser.parse();

    try std.testing.expectEqual(@as(usize, 2), parser.ast.rootFun.body.items.len);

    switch (parser.ast.rootFun.body.items[0]) {
        .statement => |stmt| switch (stmt) {
            .Compound => {},
            else => return error.ExpectedCompoundInFunction,
        },
        else => return error.ExpectedStatement,
    }
}
