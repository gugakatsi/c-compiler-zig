// Ch10 Storage duration
// Chapter 10: parser tests for static/extern declarations.
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");
const tokens_mod = CompilerCore.tokens;
const ast_mod = CompilerCore.ast;
const parser_mod = CompilerCore.parser;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;
const Parser = parser_mod.Parser;
const Declaration = ast_mod.Declaration;
const VariableDeclaration = ast_mod.VariableDeclaration;
const FunctionDeclaration = ast_mod.FunctionDeclaration;
const BinaryOperator = ast_mod.BinaryOperator;

fn tok(token_type: TokenType, word: []const u8) Token {
    return .{ .tokenType = token_type, .word = word };
}

fn expectVariableDeclaration(
    declaration: Declaration,
) !VariableDeclaration {
    return switch (declaration) {
        .VarDecl => |variable| variable,
        else => error.ExpectedVariableDeclaration,
    };
}

fn expectFunctionDeclaration(
    declaration: Declaration,
) !FunctionDeclaration {
    return switch (declaration) {
        .FuncDecl => |function| function,
        else => error.ExpectedFunctionDeclaration,
    };
}

test "parse top-level static variable" {
    const tokens = [_]Token{
        tok(.STATIC_KEYW, "static"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "counter"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const declaration = try parser.parseTopLevelDeclaration();
    const variable = try expectVariableDeclaration(declaration);

    try testing.expectEqualStrings("counter", variable.identifier);
    try testing.expect(variable.storageClass == .STATIC);
    try testing.expect(variable.init == null);
    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse top-level extern variable with reversed specifier order" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.EXTERN_KEYW, "extern"),
        tok(.IDENTIFIER, "shared"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const declaration = try parser.parseTopLevelDeclaration();
    const variable = try expectVariableDeclaration(declaration);

    try testing.expectEqualStrings("shared", variable.identifier);
    try testing.expect(variable.storageClass == .EXTERN);
    try testing.expect(variable.init == null);
    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse top-level variable without storage class" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "global"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const declaration = try parser.parseTopLevelDeclaration();
    const variable = try expectVariableDeclaration(declaration);

    try testing.expectEqualStrings("global", variable.identifier);
    try testing.expect(variable.storageClass == null);
    try testing.expect(variable.init == null);
    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse initialized static variable" {
    const tokens = [_]Token{
        tok(.STATIC_KEYW, "static"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "answer"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "42"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const declaration = try parser.parseTopLevelDeclaration();
    const variable = try expectVariableDeclaration(declaration);

    try testing.expect(variable.storageClass == .STATIC);
    const initializer_id = variable.init orelse
        return error.ExpectedInitializer;
    const initializer = parser.ast.getExpr(initializer_id) orelse
        return error.MissingInitializerExpression;

    switch (initializer) {
        .Int => |value| try testing.expectEqual(@as(i64, 42), value),
        else => return error.ExpectedIntegerInitializer,
    }

    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse initialized extern variable syntactically" {
    const tokens = [_]Token{
        tok(.EXTERN_KEYW, "extern"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "value"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "3"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const declaration = try parser.parseTopLevelDeclaration();
    const variable = try expectVariableDeclaration(declaration);

    try testing.expect(variable.storageClass == .EXTERN);
    try testing.expect(variable.init != null);
    try testing.expect(parser.peekCurrentToken() == null);
}

test "reject duplicate type specifier" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "value"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    try testing.expectError(
        error.ParserErrorInvalidTypeSpecifier,
        parser.parseTopLevelDeclaration(),
    );
}

test "reject static and extern on same declaration" {
    const tokens = [_]Token{
        tok(.STATIC_KEYW, "static"),
        tok(.EXTERN_KEYW, "extern"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "value"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    try testing.expectError(
        error.ParserErrorInvalidStorageClass,
        parser.parseTopLevelDeclaration(),
    );
}

test "reject duplicate storage class" {
    const tokens = [_]Token{
        tok(.STATIC_KEYW, "static"),
        tok(.STATIC_KEYW, "static"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "value"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    try testing.expectError(
        error.ParserErrorInvalidStorageClass,
        parser.parseTopLevelDeclaration(),
    );
}

test "reject storage class without type" {
    const tokens = [_]Token{
        tok(.EXTERN_KEYW, "extern"),
        tok(.IDENTIFIER, "value"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    try testing.expectError(
        error.ParserErrorInvalidTypeSpecifier,
        parser.parseTopLevelDeclaration(),
    );
}

test "parse static function prototype" {
    const tokens = [_]Token{
        tok(.STATIC_KEYW, "static"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "helper"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const declaration = try parser.parseTopLevelDeclaration();
    const function = try expectFunctionDeclaration(declaration);
    defer testing.allocator.free(function.params);

    try testing.expectEqualStrings("helper", function.identifier);
    try testing.expect(function.storageClass == .STATIC);
    try testing.expect(function.body == null);
    try testing.expectEqual(@as(usize, 1), function.params.len);
    try testing.expect(function.params[0].variableType == .Void);
    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse extern function prototype with parameters" {
    const tokens = [_]Token{
        tok(.INT_KEYW, "int"),
        tok(.EXTERN_KEYW, "extern"),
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

    const declaration = try parser.parseTopLevelDeclaration();
    const function = try expectFunctionDeclaration(declaration);
    defer testing.allocator.free(function.params);

    try testing.expectEqualStrings("add", function.identifier);
    try testing.expect(function.storageClass == .EXTERN);
    try testing.expectEqual(@as(usize, 2), function.params.len);
    try testing.expectEqualStrings("left", function.params[0].identifier);
    try testing.expectEqualStrings("right", function.params[1].identifier);
    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse static function definition" {
    const tokens = [_]Token{
        tok(.STATIC_KEYW, "static"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "get_value"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "7"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const declaration = try parser.parseTopLevelDeclaration();
    const function = try expectFunctionDeclaration(declaration);
    defer testing.allocator.free(function.params);
    defer if (function.body) |body| testing.allocator.free(body.items);

    try testing.expect(function.storageClass == .STATIC);
    const body = function.body orelse return error.ExpectedFunctionBody;
    try testing.expectEqual(@as(usize, 1), body.items.len);

    switch (body.items[0]) {
        .statement => |statement| switch (statement) {
            .Return => |ret| switch (ret.returnValue) {
                .Int => |value| try testing.expectEqual(@as(i64, 7), value),
                else => return error.ExpectedIntegerReturnValue,
            },
            else => return error.ExpectedReturnStatement,
        },
        else => return error.ExpectedStatement,
    }
}

test "parse block-scope static variable initializer" {
    const tokens = [_]Token{
        tok(.STATIC_KEYW, "static"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "cached"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "9"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const item = try parser.parseBlockItem();
    switch (item) {
        .declaration => |declaration| {
            const variable = try expectVariableDeclaration(declaration);
            try testing.expectEqualStrings("cached", variable.identifier);
            try testing.expect(variable.storageClass == .STATIC);
            try testing.expect(variable.init != null);
        },
        else => return error.ExpectedDeclaration,
    }

    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse block-scope extern variable" {
    const tokens = [_]Token{
        tok(.EXTERN_KEYW, "extern"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "shared"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const item = try parser.parseBlockItem();
    switch (item) {
        .declaration => |declaration| {
            const variable = try expectVariableDeclaration(declaration);
            try testing.expect(variable.storageClass == .EXTERN);
            try testing.expect(variable.init == null);
        },
        else => return error.ExpectedDeclaration,
    }

    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse block-scope extern function declaration" {
    const tokens = [_]Token{
        tok(.EXTERN_KEYW, "extern"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "helper"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const declaration = try parser.parseDeclaration(0);
    const function = try expectFunctionDeclaration(declaration);
    defer testing.allocator.free(function.params);

    try testing.expectEqualStrings("helper", function.identifier);
    try testing.expect(function.storageClass == .EXTERN);
    try testing.expect(function.body == null);
    try testing.expect(parser.peekCurrentToken() == null);
}

test "reject block-scope function definition" {
    const tokens = [_]Token{
        tok(.STATIC_KEYW, "static"),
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

test "parse static declaration in for initializer" {
    const tokens = [_]Token{
        tok(.FOR_KEYW, "for"),
        tok(.OPEN_PARENTH, "("),
        tok(.STATIC_KEYW, "static"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "i"),
        tok(.EQUALS, "="),
        tok(.CONSTANT, "0"),
        tok(.SEMICOLON, ";"),
        tok(.IDENTIFIER, "i"),
        tok(.LESS_THAN, "<"),
        tok(.CONSTANT, "1"),
        tok(.SEMICOLON, ";"),
        tok(.IDENTIFIER, "i"),
        tok(.EQUALS, "="),
        tok(.IDENTIFIER, "i"),
        tok(.PLUS_SIGN, "+"),
        tok(.CONSTANT, "1"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.SEMICOLON, ";"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const statement = try parser.parseStatement();
    switch (statement) {
        .For => |loop| switch (loop.init) {
            .Declaration => |initializer| {
                try testing.expectEqualStrings("i", initializer.decl.identifier);
                try testing.expect(initializer.decl.storageClass == .STATIC);
                try testing.expect(initializer.decl.init != null);
            },
            else => return error.ExpectedDeclarationInitializer,
        },
        else => return error.ExpectedForStatement,
    }

    try testing.expect(parser.peekCurrentToken() == null);
}

test "parse complete program with globals and functions" {
    const tokens = [_]Token{
        tok(.EXTERN_KEYW, "extern"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "shared"),
        tok(.SEMICOLON, ";"),

        tok(.STATIC_KEYW, "static"),
        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "helper"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.SEMICOLON, ";"),

        tok(.INT_KEYW, "int"),
        tok(.IDENTIFIER, "main"),
        tok(.OPEN_PARENTH, "("),
        tok(.VOID_KEYW, "void"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.OPEN_BRACE, "{"),
        tok(.RETURN_KEYW, "return"),
        tok(.CONSTANT, "0"),
        tok(.SEMICOLON, ";"),
        tok(.CLOSE_BRACE, "}"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    try parser.parse();
    try testing.expect(parser.peekCurrentToken() == null);
}

test "chapter 9 regression: function call arguments use ExprId storage" {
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
    defer if (call.args) |args| testing.allocator.free(args);

    const args = call.args orelse return error.ExpectedFunctionArguments;
    try testing.expectEqual(@as(usize, 3), args.len);

    switch (parser.ast.getExpr(args[0]).?) {
        .Int => |value| try testing.expectEqual(@as(i64, 1), value),
        else => return error.ExpectedFirstIntegerArgument,
    }

    switch (parser.ast.getExpr(args[1]).?) {
        .Var => |variable| try testing.expectEqualStrings("x", variable.identifier),
        else => return error.ExpectedVariableArgument,
    }

    switch (parser.ast.getExpr(args[2]).?) {
        .BinaryOp => |binary| {
            try testing.expectEqual(BinaryOperator.Add, binary.operator);
            switch (parser.ast.getExpr(binary.left).?) {
                .Int => |value| try testing.expectEqual(@as(i64, 2), value),
                else => return error.ExpectedIntegerLeftOperand,
            }
            switch (parser.ast.getExpr(binary.right).?) {
                .Int => |value| try testing.expectEqual(@as(i64, 3), value),
                else => return error.ExpectedIntegerRightOperand,
            }
        },
        else => return error.ExpectedBinaryArgument,
    }

    try testing.expect(parser.peekCurrentToken() == null);
}

test "chapter 9 regression: function call keeps factor precedence" {
    const tokens = [_]Token{
        tok(.IDENTIFIER, "twice"),
        tok(.OPEN_PARENTH, "("),
        tok(.CONSTANT, "4"),
        tok(.CLOSE_PARENTH, ")"),
        tok(.ASTERISK, "*"),
        tok(.CONSTANT, "3"),
    };

    var parser = Parser.init(testing.allocator, &tokens);
    defer parser.deinit();

    const expression = try parser.parseExpression(0);
    switch (expression) {
        .BinaryOp => |binary| {
            try testing.expectEqual(BinaryOperator.Multiply, binary.operator);

            switch (parser.ast.getExpr(binary.left).?) {
                .FunctionCall => |call| {
                    defer if (call.args) |args| testing.allocator.free(args);
                    try testing.expectEqualStrings("twice", call.identifier);
                },
                else => return error.ExpectedFunctionCall,
            }

            switch (parser.ast.getExpr(binary.right).?) {
                .Int => |value| try testing.expectEqual(@as(i64, 3), value),
                else => return error.ExpectedIntegerRightOperand,
            }
        },
        else => return error.ExpectedMultiplicationExpression,
    }
}
