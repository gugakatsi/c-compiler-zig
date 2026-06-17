// ch6 if-else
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

test "parse ternary conditional expression" {
    const tokens = [_]Token{
        tok(.IDENTIFIER, "x"),
        tok(.QUESTION_MARK, "?"),
        tok(.CONSTANT, "1"),
        tok(.COLON, ":"),
        tok(.CONSTANT, "2"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const expr = try parser.parseExpression(0);

    switch (expr) {
        .Conditional => |c| {
            switch (parser.ast.getExpr(c.condition).?) {
                .Var => |v| try std.testing.expectEqualStrings("x", v.identifier),
                else => return error.ExpectedConditionVar,
            }

            switch (parser.ast.getExpr(c.leftExpr).?) {
                .Int => |v| try std.testing.expectEqual(@as(i64, 1), v),
                else => return error.ExpectedLeftInt,
            }

            switch (parser.ast.getExpr(c.rightExpr).?) {
                .Int => |v| try std.testing.expectEqual(@as(i64, 2), v),
                else => return error.ExpectedRightInt,
            }
        },
        else => return error.ExpectedConditional,
    }
}

test "parse simple if statement" {
    const tokens = [_]Token{
        tok(.IF_KEYW, "if"),
        tok(.OPEN_PARENTH, "("),
        tok(.IDENTIFIER, "x"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .If => |if_stmt| {
            try std.testing.expect(if_stmt.elseStatement == null);

            switch (parser.ast.getExpr(if_stmt.cond).?) {
                .Var => |v| try std.testing.expectEqualStrings("x", v.identifier),
                else => return error.ExpectedIfCondVar,
            }

            switch (parser.ast.getStmnt(if_stmt.thenStatement).?) {
                .Return => |ret| switch (ret.returnValue) {
                    .Int => |v| try std.testing.expectEqual(@as(i64, 1), v),
                    else => return error.ExpectedReturnInt,
                },
                else => return error.ExpectedReturn,
            }
        },
        else => return error.ExpectedIfStatement,
    }
}

test "parse if else statement" {
    const tokens = [_]Token{
        tok(.IF_KEYW, "if"),
        tok(.OPEN_PARENTH, "("),
        tok(.IDENTIFIER, "x"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),
        tok(.ELSE_KEYW, "else"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "2"),
        tok(.SEMICOLON, ";"),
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
                .Return => |ret| switch (ret.returnValue) {
                    .Int => |v| try std.testing.expectEqual(@as(i64, 1), v),
                    else => return error.ExpectedThenInt,
                },
                else => return error.ExpectedThenReturn,
            }

            switch (else_stmt) {
                .Return => |ret| switch (ret.returnValue) {
                    .Int => |v| try std.testing.expectEqual(@as(i64, 2), v),
                    else => return error.ExpectedElseInt,
                },
                else => return error.ExpectedElseReturn,
            }
        },
        else => return error.ExpectedIfElse,
    }
}

test "parse else-if as nested if statement" {
    const tokens = [_]Token{
        tok(.IF_KEYW, "if"),
        tok(.OPEN_PARENTH, "("),
        tok(.IDENTIFIER, "x"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),

        tok(.ELSE_KEYW, "else"),
        tok(.IF_KEYW, "if"),
        tok(.OPEN_PARENTH, "("),
        tok(.IDENTIFIER, "y"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "2"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .If => |outer| {
            try std.testing.expect(outer.elseStatement != null);

            switch (parser.ast.getStmnt(outer.elseStatement.?).?) {
                .If => {},
                else => return error.ExpectedNestedIf,
            }
        },
        else => return error.ExpectedOuterIf,
    }
}

test "parse if statement inside function body" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),

        tok(.IF_KEYW, "if"),
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "1"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "2"),
        tok(.SEMICOLON, ";"),

        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    try parser.parse();

    try std.testing.expectEqual(@as(usize, 1), parser.ast.rootFun.body.len);

    switch (parser.ast.rootFun.body[0]) {
        .statement => |stmt| switch (stmt) {
            .If => {},
            else => return error.ExpectedIfInBody,
        },
        else => return error.ExpectedStatement,
    }
}

test "parse complex else-if chain as nested if statements" {
    const tokens = [_]Token{
        tok(.IF_KEYW, "if"),
        tok(.OPEN_PARENTH, "("),
        tok(.IDENTIFIER, "a"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),

        tok(.ELSE_KEYW, "else"),
        tok(.IF_KEYW, "if"),
        tok(.OPEN_PARENTH, "("),
        tok(.IDENTIFIER, "b"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "2"),
        tok(.SEMICOLON, ";"),

        tok(.ELSE_KEYW, "else"),
        tok(.IF_KEYW, "if"),
        tok(.OPEN_PARENTH, "("),
        tok(.IDENTIFIER, "c"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "3"),
        tok(.SEMICOLON, ";"),

        tok(.ELSE_KEYW, "else"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "4"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .If => |if_a| {
            try std.testing.expect(if_a.elseStatement != null);

            const if_b_stmt = parser.ast.getStmnt(if_a.elseStatement.?).?;
            switch (if_b_stmt) {
                .If => |if_b| {
                    try std.testing.expect(if_b.elseStatement != null);

                    const if_c_stmt = parser.ast.getStmnt(if_b.elseStatement.?).?;
                    switch (if_c_stmt) {
                        .If => |if_c| {
                            try std.testing.expect(if_c.elseStatement != null);

                            const final_else = parser.ast.getStmnt(if_c.elseStatement.?).?;
                            switch (final_else) {
                                .Return => |ret| switch (ret.returnValue) {
                                    .Int => |v| try std.testing.expectEqual(@as(i64, 4), v),
                                    else => return error.ExpectedFinalElseReturnInt,
                                },
                                else => return error.ExpectedFinalElseReturn,
                            }
                        },
                        else => return error.ExpectedThirdNestedIf,
                    }
                },
                else => return error.ExpectedSecondNestedIf,
            }
        },
        else => return error.ExpectedOuterIf,
    }
}
