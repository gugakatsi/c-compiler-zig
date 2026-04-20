const std = @import("std");

const tokens_mod = @import("./tokens.zig");
const trees = @import("./ast.zig");

const Tree = trees.Tree;
const Function = trees.Function;
const Statement = trees.Statement;
const ReturnStatement = trees.ReturnStatement;
const Expr = trees.Expr;
const UnaryOperand = trees.UnaryOperand;
const UnaryOperator = trees.UnaryOperator;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

// exp = Constant(int) | Unary(unary_operator, exp)
// unary_operator = Complement | Negate

// Grammar: <exp> ::= <int> | <unop> <exp> | "(" <exp> ")"
// <unop> ::= "-" | "~"
pub const Parser = struct {
    allocator: std.mem.Allocator,
    tokens: []const Token,
    tokenCursor: usize = 0,
    ast: Tree,

    pub fn init(allocator: std.mem.Allocator, tokens: []const Token) Parser {
        return .{
            .allocator = allocator,
            .tokens = tokens,
            .tokenCursor = 0,
            .ast = Tree.init(allocator),
        };
    }

    pub fn deinit(self: *Parser) void {
        self.ast.deinit();
    }

    pub fn parse(self: *Parser) !void {
        try self.parseFunction();
        if (self.peekCurrentToken() != null) {
            return error.ParserTrailingTokens;
        }
    }

    // <function> ::= "int" <identifier> "(" "void" ")" "{" <statement> "}"
    pub fn parseFunction(self: *Parser) !void {
        try self.expect(TokenType.INT_KEYW);
        _ = self.takeToken();

        try self.expect(TokenType.IDENTIFIER);
        const identifier = self.takeToken();

        try self.expectAndAdvance(TokenType.OPEN_PARENTH);
        try self.expectAndAdvance(TokenType.VOID_KEYW);
        try self.expectAndAdvance(TokenType.CLOSE_PARENTH);
        try self.expectAndAdvance(TokenType.OPEN_BRACE);

        const statement = try self.parseStatement();

        try self.expectAndAdvance(TokenType.CLOSE_BRACE);

        self.ast.rootFun = Function{
            .name = identifier.word,
            .body = statement,
        };
    }

    // <statement> ::= "return" <exp> ";"
    pub fn parseStatement(self: *Parser) !Statement {
        const tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;

        if (tokn.tokenType == .RETURN_KEYW) {
            try self.expectAndAdvance(TokenType.RETURN_KEYW);
            const expr = try self.parseExpression();
            try self.expectAndAdvance(TokenType.SEMICOLON);

            return Statement{
                .Return = ReturnStatement{
                    .returnValue = expr,
                },
            };
        }

        return error.ParserNoSuchStatement;
    }

    // <exp> ::= <int>
    pub fn parseExpression(self: *Parser) !Expr {
        const nextToken = self.peekCurrentToken();
        switch (nextToken.?.tokenType) {
            .CONSTANT => {
                return Expr{ .Int = try self.parseInteger() };
            },
            .NEGATION_OP => {
                const operator = try self.parseUnaryOp();
                const innerExp = try self.parseExpression();

                try self.ast.appendExpr(innerExp);
                const currExprPointer: *Expr = try self.ast.getLastExpr();
                return Expr{
                    .UnaryOp = UnaryOperand{
                        .operator = operator,
                        .expr = currExprPointer,
                    },
                };
            },
            .COMPLEMENT_OP => {
                const operator = try self.parseUnaryOp();
                const innerExp = try self.parseExpression();

                try self.ast.appendExpr(innerExp);
                const currExprPointer: *Expr = try self.ast.getLastExpr();
                return Expr{
                    .UnaryOp = UnaryOperand{
                        .operator = operator,
                        .expr = currExprPointer,
                    },
                };
            },
            .OPEN_PARENTH => {
                self.advance();
                const innerExp = try self.parseExpression();
                try self.expect(TokenType.CLOSE_PARENTH);
                return innerExp;
            },
            else => {
                return error.ParserMailFormedExpression;
            },
        }
    }

    pub fn parseUnaryOp(self: *Parser) !UnaryOperator {
        const op = self.peekCurrentToken();

        switch (op.?.tokenType) {
            .COMPLEMENT_OP => {
                return UnaryOperator.COMPLEMENT;
            },
            .NEGATION_OP => {
                return UnaryOperator.NEGATE;
            },
            else => {
                return error.ParserErrorDuringUnaryOperatorParsing;
            },
        }

        self.advance();
    }

    pub fn parseInteger(self: *Parser) !i64 {
        const token = self.takeToken();
        const value = try std.fmt.parseInt(i64, token.word, 10);
        return value;
    }

    pub fn peekCurrentToken(self: *Parser) ?Token {
        if (self.tokenCursor >= self.tokens.len) return null;
        return self.tokens[self.tokenCursor];
    }

    pub fn takeToken(self: *Parser) Token {
        const token = self.tokens[self.tokenCursor];
        self.advance();
        return token;
    }

    pub fn advance(self: *Parser) void {
        if (self.tokenCursor < self.tokens.len) {
            self.tokenCursor += 1;
        }
    }

    pub fn expectAndAdvance(self: *Parser, tokenType: TokenType) !void {
        try self.expect(tokenType);
        self.advance();
    }

    pub fn expectOptional(self: *Parser, tokenType: TokenType) ?Token {
        const actual = self.peekCurrentToken();
        if (actual.?.tokenType == tokenType) {
            return actual;
        }
        return null;
    }

    pub fn expect(self: *Parser, tokenType: TokenType) !void {
        const actual = self.peekCurrentToken() orelse {
            std.debug.print("[Parser error] unexpected EOF, expected {any}\n", .{tokenType});
            return error.ParserUnexpectedEOF;
        };

        if (actual.tokenType != tokenType) {
            std.debug.print(
                "[Parser error] wrong token at {d}, got {any}, expected {any}\n",
                .{ self.tokenCursor, actual.tokenType, tokenType },
            );
            return error.ParserExpectErrorWrongToken;
        }
    }
};

// const testing = std.testing;

// const parser_mod = @import("./parser.zig");
// const ast_mod = @import("./ast.zig");

// fn tok(token_type: TokenType, word: []const u8) Token {
//     return .{
//         .tokenType = token_type,
//         .word = word,
//     };
// }

// test "parseInteger parses constant token" {
//     var toks = [_]Token{
//         tok(.CONSTANT, "123"),
//     };

//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();

//     const value = try parser.parseInteger();
//     try testing.expectEqual(@as(i64, 123), value);
//     try testing.expectEqual(@as(usize, 1), parser.tokenCursor);
// }

// test "parseExpression parses int expression" {
//     var toks = [_]Token{
//         tok(.CONSTANT, "42"),
//     };

//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();

//     const expr = try parser.parseExpression();

//     switch (expr) {
//         .Int => |value| try testing.expectEqual(@as(i64, 42), value),
//     }

//     try testing.expectEqual(@as(usize, 1), parser.tokenCursor);
// }

// test "parseStatement parses return statement" {
//     var toks = [_]Token{
//         tok(.RETURN_KEYW, "return"),
//         tok(.CONSTANT, "7"),
//         tok(.SEMICOLON, ";"),
//     };

//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();

//     const stmt = try parser.parseStatement();

//     switch (stmt) {
//         .Return => |ret_stmt| {
//             switch (ret_stmt.returnValue) {
//                 .Int => |value| try testing.expectEqual(@as(i64, 7), value),
//             }
//         },
//     }

//     try testing.expectEqual(@as(usize, 3), parser.tokenCursor);
// }

// test "parseFunction parses int main void return constant" {
//     var toks = [_]Token{
//         tok(.INT_KEYW, "int"),
//         tok(.IDENTIFIER, "main"),
//         tok(.OPEN_PARENTH, "("),
//         tok(.VOID_KEYW, "void"),
//         tok(.CLOSE_PARENTH, ")"),
//         tok(.OPEN_BRACE, "{"),
//         tok(.RETURN_KEYW, "return"),
//         tok(.CONSTANT, "2"),
//         tok(.SEMICOLON, ";"),
//         tok(.CLOSE_BRACE, "}"),
//     };

//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();

//     try parser.parseFunction();

//     // parser.ast.prettyPrint();

//     // try testing.expectEqualStrings("main", parser.ast.rootFun.name);

//     switch (parser.ast.rootFun.body) {
//         .Return => |ret_stmt| {
//             switch (ret_stmt.returnValue) {
//                 .Int => |value| {
//                     std.debug.print("VALUE {any}", .{value});
//                     try testing.expect(value == 2);
//                 },
//             }
//         },
//     }

//     try testing.expectEqual(@as(usize, 10), parser.tokenCursor);
// }

// test "parse parses full token stream" {
//     var toks = [_]Token{
//         tok(.INT_KEYW, "int"),
//         tok(.IDENTIFIER, "main"),
//         tok(.OPEN_PARENTH, "("),
//         tok(.VOID_KEYW, "void"),
//         tok(.CLOSE_PARENTH, ")"),
//         tok(.OPEN_BRACE, "{"),
//         tok(.RETURN_KEYW, "return"),
//         tok(.CONSTANT, "99"),
//         tok(.SEMICOLON, ";"),
//         tok(.CLOSE_BRACE, "}"),
//     };

//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();

//     try parser.parse();

//     try testing.expectEqualStrings("main", parser.ast.rootFun.name);
//     try testing.expectEqual(@as(usize, 10), parser.tokenCursor);
// }

// test "parse returns trailing tokens error" {
//     var toks = [_]Token{
//         tok(.INT_KEYW, "int"),
//         tok(.IDENTIFIER, "main"),
//         tok(.OPEN_PARENTH, "("),
//         tok(.VOID_KEYW, "void"),
//         tok(.CLOSE_PARENTH, ")"),
//         tok(.OPEN_BRACE, "{"),
//         tok(.RETURN_KEYW, "return"),
//         tok(.CONSTANT, "1"),
//         tok(.SEMICOLON, ";"),
//         tok(.CLOSE_BRACE, "}"),
//         tok(.CONSTANT, "123"),
//     };

//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();

//     try testing.expectError(error.ParserTrailingTokens, parser.parse());
// }

// test "parseFunction fails when first token is not int keyword" {
//     var toks = [_]Token{
//         tok(.CONSTANT, "123"),
//         tok(.IDENTIFIER, "main"),
//         tok(.OPEN_PARENTH, "("),
//         tok(.VOID_KEYW, "void"),
//         tok(.CLOSE_PARENTH, ")"),
//         tok(.OPEN_BRACE, "{"),
//         tok(.RETURN_KEYW, "return"),
//         tok(.CONSTANT, "1"),
//         tok(.SEMICOLON, ";"),
//         tok(.CLOSE_BRACE, "}"),
//     };

//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();

//     try testing.expectError(error.ParserExpectErrorWrongToken, parser.parseFunction());
// }

// test "parseStatement fails on unsupported statement" {
//     var toks = [_]Token{
//         tok(.IDENTIFIER, "x"),
//     };

//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();

//     try testing.expectError(error.ParserNoSuchStatement, parser.parseStatement());
// }

// test "parseExpression fails when token is not constant" {
//     var toks = [_]Token{
//         tok(.IDENTIFIER, "abc"),
//     };

//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();

//     try testing.expectError(error.ParserExpectErrorWrongToken, parser.parseExpression());
// }

// test "parseInteger fails on invalid integer text" {
//     var toks = [_]Token{
//         tok(.CONSTANT, "abc"),
//     };

//     var parser = Parser.init(testing.allocator, toks[0..]);
//     defer parser.deinit();

//     try testing.expectError(error.InvalidCharacter, parser.parseInteger());
// }
