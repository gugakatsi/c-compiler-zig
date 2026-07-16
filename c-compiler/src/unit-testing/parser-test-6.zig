// Ch8 Loops
const std = @import("std");
const testing = std.testing;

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

test "parse while statement" {
    const tokens = [_]Token{
        tok(.WHILE_KEYW, "while"),
        tok(.OPEN_PARENTH, "("),
        tok(.IDENTIFIER, "x"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.BREAK_KEYW, "break"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .While => |w| {
            try std.testing.expect(parser.ast.getExpr(w.condition) != null);
            const body = parser.ast.getStmnt(w.body).?;
            switch (body) {
                .Break => {},
                else => return error.ExpectedBreakBody,
            }
        },
        else => return error.ExpectedWhile,
    }
}

test "parse do while statement" {
    const tokens = [_]Token{
        tok(.DO_KEYW, "do"),
        tok(.CONTINUE_KEYW, "continue"),
        tok(.SEMICOLON, ";"),
        tok(.WHILE_KEYW, "while"),
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "1"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .DoWhile => |dw| {
            try std.testing.expect(parser.ast.getExpr(dw.condition) != null);
            const body = parser.ast.getStmnt(dw.body).?;
            switch (body) {
                .Continue => {},
                else => return error.ExpectedContinueBody,
            }
        },
        else => return error.ExpectedDoWhile,
    }
}

test "parse for with empty clauses" {
    const tokens = [_]Token{
        tok(.FOR_KEYW, "for"),
        tok(.OPEN_PARENTH, "("),
        tok(.SEMICOLON, ";"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.BREAK_KEYW, "break"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .For => |f| {
            switch (f.init) {
                .InitExpr => |init| try std.testing.expect(init.expr == null),
                else => return error.ExpectedEmptyInitExpr,
            }

            try std.testing.expect(f.condition == null);
            try std.testing.expect(f.exp == null);

            const body = parser.ast.getStmnt(f.body).?;
            switch (body) {
                .Break => {},
                else => return error.ExpectedBreakBody,
            }
        },
        else => return error.ExpectedFor,
    }
}

test "parse for with expression init condition post" {
    const tokens = [_]Token{
        tok(.FOR_KEYW, "for"),
        tok(.OPEN_PARENTH, "("),

        tok(.IDENTIFIER, "i"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "0"),
        tok(.SEMICOLON, ";"),

        tok(.IDENTIFIER, "i"),
        tok(.LESS_THAN, "<"),
        tok(.CONSTANT, "3"),
        tok(.SEMICOLON, ";"),

        tok(.IDENTIFIER, "i"),
        tok(.EQUALS, "="),
        tok(.IDENTIFIER, "i"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "1"),

        tok(.CLOSE_PARENTH, ")"),
        tok(.CONTINUE_KEYW, "continue"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .For => |f| {
            switch (f.init) {
                .InitExpr => |init| try std.testing.expect(init.expr != null),
                else => return error.ExpectedInitExpr,
            }

            try std.testing.expect(f.condition != null);
            try std.testing.expect(f.exp != null);

            const body = parser.ast.getStmnt(f.body).?;
            switch (body) {
                .Continue => {},
                else => return error.ExpectedContinueBody,
            }
        },
        else => return error.ExpectedFor,
    }
}

test "parse for with declaration init" {
    const tokens = [_]Token{
        tok(.FOR_KEYW, "for"),
        tok(.OPEN_PARENTH, "("),

        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "i"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "0"),
        tok(.SEMICOLON, ";"),

        tok(.IDENTIFIER, "i"),
        tok(.LESS_THAN, "<"),
        tok(.CONSTANT, "10"),
        tok(.SEMICOLON, ";"),

        tok(.IDENTIFIER, "i"),
        tok(.EQUALS, "="),
        tok(.IDENTIFIER, "i"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "1"),

        tok(.CLOSE_PARENTH, ")"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .For => |f| {
            switch (f.init) {
                .Declaration => |initDecl| {
                    try std.testing.expectEqualStrings("i", initDecl.decl.identifier);
                    try std.testing.expect(initDecl.decl.init != null);
                },
                else => return error.ExpectedDeclarationInit,
            }

            try std.testing.expect(f.condition != null);
            try std.testing.expect(f.exp != null);
        },
        else => return error.ExpectedFor,
    }
}

test "parse while with compound body" {
    const tokens = [_]Token{
        tok(.WHILE_KEYW, "while"),
        tok(.OPEN_PARENTH, "("),
        tok(.IDENTIFIER, "x"),
        tok(.CLOSE_PARENTH, ")"),

        tok(.OPEN_BRACE, "{"),
        tok(.BREAK_KEYW, "break"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(std.testing.allocator, &tokens);
    defer parser.deinit();

    const stmt = try parser.parseStatement();

    switch (stmt) {
        .While => |w| {
            const body = parser.ast.getStmnt(w.body).?;
            switch (body) {
                .Compound => |compound| {
                    const block = parser.ast.getBlock(compound.block).?;
                    try std.testing.expectEqual(@as(usize, 1), block.items.len);
                },
                else => return error.ExpectedCompoundBody,
            }
        },
        else => return error.ExpectedWhile,
    }
}

// test "parse function with mixed loops" {
//     const tokens = [_]Token{
//         tok(.INT_KEYW, "int"),
//         tok(.IDENTIFIER, "main"),
//         tok(.OPEN_PARENTH, "("),
//         tok(.VOID_KEYW, "void"),
//         tok(.CLOSE_PARENTH, ")"),
//         tok(.OPEN_BRACE, "{"),

//         tok(.WHILE_KEYW, "while"),
//         tok(.OPEN_PARENTH, "("),
//         tok(.CONSTANT, "0"),
//         tok(.CLOSE_PARENTH, ")"),
//         tok(.BREAK_KEYW, "break"),
//         tok(.SEMICOLON, ";"),

//         tok(.FOR_KEYW, "for"),
//         tok(.OPEN_PARENTH, "("),
//         tok(.SEMICOLON, ";"),
//         tok(.SEMICOLON, ";"),
//         tok(.CLOSE_PARENTH, ")"),
//         tok(.CONTINUE_KEYW, "continue"),
//         tok(.SEMICOLON, ";"),

//         tok(.RETURN_KEYW, "return"),
//         tok(.CONSTANT, "0"),
//         tok(.SEMICOLON, ";"),

//         tok(.CLOSE_BRACE, "}"),
//     };

//     var parser = Parser.init(std.testing.allocator, &tokens);
//     defer parser.deinit();

//     try parser.parse();

//     // try std.testing.expectEqual(@as(usize, 3), parser.ast.rootFun.body.items.len);

//     // switch (parser.ast.rootFun.body.items[0]) {
//     //     .statement => |s| switch (s) {
//     //         .While => {},
//     //         else => return error.ExpectedWhile,
//     //     },
//     //     else => return error.ExpectedStatement,
//     // }

//     // switch (parser.ast.rootFun.body.items[1]) {
//     //     .statement => |s| switch (s) {
//     //         .For => {},
//     //         else => return error.ExpectedFor,
//     //     },
//     //     else => return error.ExpectedStatement,
//     // }

//     // switch (parser.ast.rootFun.body.items[2]) {
//     //     .statement => |s| switch (s) {
//     //         .Return => {},
//     //         else => return error.ExpectedReturn,
//     //     },
//     //     else => return error.ExpectedStatement,
//     // }
// }

test "parse function with mixed loops" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),

        tok(.WHILE_KEYW, "while"),
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "0"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.BREAK_KEYW, "break"),
        tok(.SEMICOLON, ";"),

        tok(.FOR_KEYW, "for"),
        tok(.OPEN_PARENTH, "("),
        tok(.SEMICOLON, ";"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.CONTINUE_KEYW, "continue"),
        tok(.SEMICOLON, ";"),

        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "0"),
        tok(.SEMICOLON, ";"),

        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    try parser.parse();

    try testing.expectEqual(
        @as(usize, 1),
        parser.ast.funs.items.len,
    );

    const function = parser.ast.funs.items[0];

    try testing.expectEqualStrings(
        "main",
        function.identifier,
    );

    const body = function.body orelse
        return error.ExpectedFunctionBody;

    try testing.expectEqual(
        @as(usize, 3),
        body.items.len,
    );

    switch (body.items[0]) {
        .statement => |statement| {
            switch (statement) {
                .While => |whileStatement| {
                    const condition =
                        parser.ast.getExpr(
                            whileStatement.condition,
                        ) orelse
                        return error.MissingWhileCondition;

                    switch (condition) {
                        .Int => |value| {
                            try testing.expectEqual(
                                @as(i64, 0),
                                value,
                            );
                        },
                        else => {
                            return error.ExpectedIntegerCondition;
                        },
                    }

                    const whileBody =
                        parser.ast.getStmnt(
                            whileStatement.body,
                        ) orelse
                        return error.MissingWhileBody;

                    switch (whileBody) {
                        .Break => {},
                        else => return error.ExpectedBreakBody,
                    }
                },
                else => return error.ExpectedWhile,
            }
        },
        else => return error.ExpectedStatement,
    }

    switch (body.items[1]) {
        .statement => |statement| {
            switch (statement) {
                .For => |forStatement| {
                    switch (forStatement.init) {
                        .InitExpr => |init| {
                            try testing.expect(
                                init.expr == null,
                            );
                        },
                        else => return error.ExpectedEmptyForInit,
                    }

                    try testing.expect(
                        forStatement.condition == null,
                    );

                    try testing.expect(
                        forStatement.exp == null,
                    );

                    const forBody =
                        parser.ast.getStmnt(
                            forStatement.body,
                        ) orelse
                        return error.MissingForBody;

                    switch (forBody) {
                        .Continue => {},
                        else => {
                            return error.ExpectedContinueBody;
                        },
                    }
                },
                else => return error.ExpectedFor,
            }
        },
        else => return error.ExpectedStatement,
    }

    switch (body.items[2]) {
        .statement => |statement| {
            switch (statement) {
                .Return => |returnStatement| {
                    switch (returnStatement.returnValue) {
                        .Int => |value| {
                            try testing.expectEqual(
                                @as(i64, 0),
                                value,
                            );
                        },
                        else => {
                            return error.ExpectedIntegerReturnValue;
                        },
                    }
                },
                else => return error.ExpectedReturn,
            }
        },
        else => return error.ExpectedStatement,
    }

    try testing.expect(parser.peekCurrentToken() == null);
}
