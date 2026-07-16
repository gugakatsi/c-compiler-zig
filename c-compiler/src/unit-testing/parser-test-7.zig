// Ch9 Functions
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

fn tok(t: TokenType, word: []const u8) Token {
    return .{
        .tokenType = t,
        .word = word,
    };
}

test "parse function declaration with void parameters" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "foo"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const function = try parser.parseFunction();
    defer testing.allocator.free(function.params);

    try testing.expectEqualStrings("foo", function.identifier);
    try testing.expect(function.body == null);

    // The current parser represents void as one synthetic parameter.
    try testing.expectEqual(@as(usize, 1), function.params.len);
    try testing.expectEqualStrings("", function.params[0].identifier);
    try testing.expect(function.params[0].variableType == .Void);

    // The declaration semicolon must have been consumed.
    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse function declaration with integer parameters" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "add"),
        tok(.OPEN_PARENTH, "("),

        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "left"),
        tok(.COMMA, ","),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "right"),

        tok(.CLOSE_PARENTH, ")"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const function = try parser.parseFunction();
    defer testing.allocator.free(function.params);

    try testing.expectEqualStrings("add", function.identifier);
    try testing.expect(function.body == null);

    try testing.expectEqual(@as(usize, 2), function.params.len);

    try testing.expect(function.params[0].variableType == .Int);
    try testing.expectEqualStrings("left", function.params[0].identifier);

    try testing.expect(function.params[1].variableType == .Int);
    try testing.expectEqualStrings("right", function.params[1].identifier);

    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse function definition with parameters and return statement" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "identity"),
        tok(.OPEN_PARENTH, "("),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "value"),
        tok(.CLOSE_PARENTH, ")"),

        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.IDENTIFIER, "value"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const function = try parser.parseFunction();
    defer testing.allocator.free(function.params);
    defer if (function.body) |body| {
        testing.allocator.free(body.items);
    };

    try testing.expectEqualStrings("identity", function.identifier);
    try testing.expectEqual(@as(usize, 1), function.params.len);
    try testing.expectEqualStrings(
        "value",
        function.params[0].identifier,
    );

    const body = function.body orelse
        return error.ExpectedFunctionBody;

    try testing.expectEqual(@as(usize, 1), body.items.len);

    switch (body.items[0]) {
        .statement => |statement| switch (statement) {
            .Return => |return_statement| {
                switch (return_statement.returnValue) {
                    .Var => |variable| {
                        try testing.expectEqualStrings(
                            "value",
                            variable.identifier,
                        );
                    },
                    else => return error.ExpectedVariableReturnValue,
                }
            },
            else => return error.ExpectedReturnStatement,
        },
        else => return error.ExpectedStatement,
    }

    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse block scope function declaration" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "helper"),
        tok(.OPEN_PARENTH, "("),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "value"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const declaration = try parser.parseDeclaration(0);

    switch (declaration) {
        .FuncDecl => |function| {
            defer testing.allocator.free(function.params);

            try testing.expectEqualStrings(
                "helper",
                function.identifier,
            );
            try testing.expect(function.body == null);
            try testing.expectEqual(
                @as(usize, 1),
                function.params.len,
            );
            try testing.expectEqualStrings(
                "value",
                function.params[0].identifier,
            );
        },
        else => return error.ExpectedFunctionDeclaration,
    }

    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse function call with no arguments" {
    const tokens = [_]Token{
        tok(.IDENTIFIER, "get_value"),
        tok(.OPEN_PARENTH, "("),
        tok(.CLOSE_PARENTH, ")"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const call = try parser.parseFunctionCall();

    try testing.expectEqualStrings("get_value", call.identifier);
    try testing.expect(call.args == null);
    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse function call with multiple arguments" {
    const tokens = [_]Token{
        tok(.IDENTIFIER, "add"),
        tok(.OPEN_PARENTH, "("),

        tok(.CONSTANT, "1"),
        tok(.COMMA, ","),

        tok(.IDENTIFIER, "x"),
        tok(.COMMA, ","),

        tok(.CONSTANT, "2"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "3"),

        tok(.CLOSE_PARENTH, ")"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const call = try parser.parseFunctionCall();

    defer if (call.args) |args| {
        testing.allocator.free(args);
    };

    try testing.expectEqualStrings("add", call.identifier);

    const args = call.args orelse
        return error.ExpectedFunctionArguments;

    try testing.expectEqual(@as(usize, 3), args.len);

    // Function arguments are ExprId values, so retrieve their
    // expressions from the AST before inspecting their variants.
    const firstArg = parser.ast.getExpr(args[0]) orelse
        return error.MissingFirstArgumentExpression;

    const secondArg = parser.ast.getExpr(args[1]) orelse
        return error.MissingSecondArgumentExpression;

    const thirdArg = parser.ast.getExpr(args[2]) orelse
        return error.MissingThirdArgumentExpression;

    switch (firstArg) {
        .Int => |value| {
            try testing.expectEqual(
                @as(i64, 1),
                value,
            );
        },
        else => return error.ExpectedFirstIntegerArgument,
    }

    switch (secondArg) {
        .Var => |variable| {
            try testing.expectEqualStrings(
                "x",
                variable.identifier,
            );
        },
        else => return error.ExpectedVariableArgument,
    }

    switch (thirdArg) {
        .BinaryOp => |binary| {
            try testing.expectEqual(
                BinaryOperator.Add,
                binary.operator,
            );

            const left = parser.ast.getExpr(binary.left) orelse
                return error.MissingBinaryLeftOperand;

            const right = parser.ast.getExpr(binary.right) orelse
                return error.MissingBinaryRightOperand;

            switch (left) {
                .Int => |value| {
                    try testing.expectEqual(
                        @as(i64, 2),
                        value,
                    );
                },
                else => return error.ExpectedIntegerLeftOperand,
            }

            switch (right) {
                .Int => |value| {
                    try testing.expectEqual(
                        @as(i64, 3),
                        value,
                    );
                },
                else => return error.ExpectedIntegerRightOperand,
            }
        },
        else => return error.ExpectedBinaryArgument,
    }

    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse function call as expression factor" {
    const tokens = [_]Token{
        tok(.IDENTIFIER, "square"),
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "4"),
        tok(.CLOSE_PARENTH, ")"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const expression = try parser.parseFactor();

    switch (expression) {
        .FunctionCall => |call| {
            defer if (call.args) |args| {
                testing.allocator.free(args);
            };

            try testing.expectEqualStrings(
                "square",
                call.identifier,
            );

            const args = call.args orelse
                return error.ExpectedFunctionArguments;

            try testing.expectEqual(
                @as(usize, 1),
                args.len,
            );

            // args[0] is an ExprId, so retrieve the expression
            // from the parser's AST storage.
            const argument = parser.ast.getExpr(args[0]) orelse
                return error.MissingArgumentExpression;

            switch (argument) {
                .Int => |value| {
                    try testing.expectEqual(
                        @as(i64, 4),
                        value,
                    );
                },
                else => return error.ExpectedIntegerArgument,
            }
        },
        else => return error.ExpectedFunctionCall,
    }

    try testing.expect(parser.peekCurrentToken() == null);
}

test "function call has factor precedence" {
    const tokens = [_]Token{
        tok(.IDENTIFIER, "add"),
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "1"),
        tok(.COMMA, ","),
        tok(.CONSTANT, "2"),
        tok(.CLOSE_PARENTH, ")"),

        tok(.ASTERISK, "*"),
        tok(.CONSTANT, "3"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const expression = try parser.parseExpression(0);

    switch (expression) {
        .BinaryOp => |binary| {
            try testing.expectEqual(
                BinaryOperator.Multiply,
                binary.operator,
            );

            const left = parser.ast.getExpr(binary.left) orelse
                return error.MissingLeftExpression;

            const right = parser.ast.getExpr(binary.right) orelse
                return error.MissingRightExpression;

            switch (left) {
                .FunctionCall => |call| {
                    // parseFunctionArgs() allocated this ExprId slice.
                    defer if (call.args) |args| {
                        testing.allocator.free(args);
                    };

                    try testing.expectEqualStrings(
                        "add",
                        call.identifier,
                    );

                    const args = call.args orelse
                        return error.ExpectedFunctionArguments;

                    try testing.expectEqual(
                        @as(usize, 2),
                        args.len,
                    );

                    const firstArg =
                        parser.ast.getExpr(args[0]) orelse
                        return error.MissingFirstArgument;

                    const secondArg =
                        parser.ast.getExpr(args[1]) orelse
                        return error.MissingSecondArgument;

                    switch (firstArg) {
                        .Int => |value| {
                            try testing.expectEqual(
                                @as(i64, 1),
                                value,
                            );
                        },
                        else => return error.ExpectedFirstInteger,
                    }

                    switch (secondArg) {
                        .Int => |value| {
                            try testing.expectEqual(
                                @as(i64, 2),
                                value,
                            );
                        },
                        else => return error.ExpectedSecondInteger,
                    }
                },
                else => return error.ExpectedFunctionCall,
            }

            switch (right) {
                .Int => |value| {
                    try testing.expectEqual(
                        @as(i64, 3),
                        value,
                    );
                },
                else => return error.ExpectedIntegerRightOperand,
            }
        },
        else => return error.ExpectedMultiplicationExpression,
    }
}

test "parse function call expression statement" {
    const tokens = [_]Token{
        tok(.IDENTIFIER, "print_value"),
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "42"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const statement = try parser.parseStatement();

    switch (statement) {
        .Expression => |expression| switch (expression) {
            .FunctionCall => |call| {
                defer if (call.args) |args| {
                    testing.allocator.free(args);
                };

                try testing.expectEqualStrings(
                    "print_value",
                    call.identifier,
                );

                const args = call.args orelse
                    return error.ExpectedFunctionArguments;

                try testing.expectEqual(@as(usize, 1), args.len);
            },
            else => return error.ExpectedFunctionCall,
        },
        else => return error.ExpectedExpressionStatement,
    }

    try testing.expect(parser.peekCurrentToken() == null);
}

test "reject function parameter without identifier" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "broken"),
        tok(.OPEN_PARENTH, "("),
        tok(.INT_KEYW, "int"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    try testing.expectError(
        error.ParserExpectErrorWrongToken,
        parser.parseFunction(),
    );
}

test "reject block scope function definition" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "nested"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    try testing.expectError(
        error.ParserExpectErrorWrongToken,
        parser.parseDeclaration(0),
    );
}
