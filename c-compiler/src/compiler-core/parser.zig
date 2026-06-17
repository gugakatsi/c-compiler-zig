const std = @import("std");

const utilities = @import("utilities");
const tokens_mod = @import("./tokens.zig");
const trees = @import("./ast.zig");

const Tree = trees.Tree;
const Function = trees.Function;
const Statement = trees.Statement;
const ReturnStatement = trees.ReturnStatement;
const Expr = trees.Expr;
const UnaryOperand = trees.UnaryOperand;
const UnaryOperator = trees.UnaryOperator;
const BinaryOperand = trees.BinaryOperand;
const BinaryOperator = trees.BinaryOperator;
const BlockItem = trees.BlockItem;
const Var = trees.Var;
const Assignment = trees.Assignment;
const Declaration = trees.Declaration;
const StatementId = trees.StatementId;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

const OperatorPrecedenceHelper = tokens_mod.OperatorPrecedenceHelper;
const UuidGen = utilities.uuid.UUID;

// exp = Constant(int) | Unary(unary_operator, exp)
// unary_operator = Complement | Negate

// Grammar: <exp> ::= <int> | <unop> <exp> | "(" <exp> ")"
// <unop> ::= "-" | "~"
pub const Parser = struct {
    allocator: std.mem.Allocator,
    tokens: []const Token,
    tokenCursor: usize = 0,
    ast: Tree,

    // blockItems
    blockItems: std.ArrayList(BlockItem) = .empty,

    // operator precMap
    uuid: UuidGen,
    operatorPrecMap: OperatorPrecedenceHelper,

    pub fn init(allocator: std.mem.Allocator, tokens: []const Token) Parser {
        var prec = OperatorPrecedenceHelper.init(allocator);
        prec.populatePrecMap() catch unreachable;

        return .{
            .allocator = allocator,
            .tokens = tokens,
            .tokenCursor = 0,
            .ast = Tree.init(allocator),
            .operatorPrecMap = prec,
            .blockItems = .empty,
            .uuid = .{},
        };
    }
    pub fn deinit(self: *Parser) void {
        self.ast.deinit();
        self.operatorPrecMap.deinit();
        self.blockItems.deinit(self.allocator);
    }

    pub fn parse(self: *Parser) !void {
        try self.parseFunction();
        if (self.peekCurrentToken() != null) {
            return error.ParserTrailingTokens;
        }
    }

    // <function> ::= "int" <identifier> "(" "void" ")" "{" <statement> "}"
    // ->
    // <function> ::= "int" <identifier> "(" "void" ")" "{" { <block-item> } "}"
    pub fn parseFunction(self: *Parser) !void {
        try self.expect(TokenType.INT_KEYW);
        _ = self.takeToken();

        try self.expect(TokenType.IDENTIFIER);
        const identifier = self.takeToken();

        try self.expectAndAdvance(TokenType.OPEN_PARENTH);
        try self.expectAndAdvance(TokenType.VOID_KEYW);
        try self.expectAndAdvance(TokenType.CLOSE_PARENTH);
        try self.expectAndAdvance(TokenType.OPEN_BRACE);

        while (true) {
            const tok = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
            if (tok.tokenType == TokenType.CLOSE_BRACE) break;

            const nextBlockItem = try self.parseBlockItem();
            try self.blockItems.append(self.allocator, nextBlockItem);
        }

        try self.expectAndAdvance(TokenType.CLOSE_BRACE);

        self.ast.rootFun = Function{
            .name = identifier.word,
            .body = self.blockItems.items,
        };
    }

    pub fn parseBlockItem(self: *Parser) !BlockItem {
        const tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
        if (std.mem.eql(u8, tokn.word, "int")) {
            const declarationExpr = try self.parseDeclaration(0);
            return BlockItem{
                .declaration = declarationExpr,
            };
        } else {
            const statement = try self.parseStatement();
            return BlockItem{ .statement = statement };
        }
    }

    // Declaration
    // <declaration> ::= "int" <identifier> [ "=" <exp> ] ";"
    pub fn parseDeclaration(self: *Parser, minPrec: i32) !Declaration {
        try self.expectAndAdvance(TokenType.INT_KEYW);

        try self.expect(TokenType.IDENTIFIER);
        const name = self.takeToken();

        const next = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;

        if (next.tokenType == TokenType.SEMICOLON) {
            self.advance();
            return .{ .identifier = name.word };
        }

        try self.expectAndAdvance(TokenType.EQUALS);

        const initExpr = try self.parseExpression(minPrec);
        const uid = self.uuid.getUid();
        try self.ast.appendExpr(uid, initExpr);

        try self.expectAndAdvance(TokenType.SEMICOLON);

        return .{
            .identifier = name.word,
            .init = uid,
        };
    }

    // <statement> ::= "return" <exp> ";"
    pub fn parseStatement(self: *Parser) !Statement {
        var tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;

        if (tokn.tokenType == .RETURN_KEYW) {
            try self.expectAndAdvance(TokenType.RETURN_KEYW);
            const expr = try self.parseExpression(0);
            std.debug.print("Current token {any}", .{self.tokens[self.tokenCursor]});
            try self.expectAndAdvance(TokenType.SEMICOLON);

            return Statement{
                .Return = ReturnStatement{
                    .returnValue = expr,
                },
            };
        } else if (tokn.tokenType == TokenType.IF_KEYW) {
            self.advance();
            try self.expectAndAdvance(TokenType.OPEN_PARENTH);
            // If <statement>
            const cond = try self.parseExpression(0);
            const condId = self.uuid.getUid();
            try self.ast.appendExpr(condId, cond);
            try self.expectAndAdvance(TokenType.CLOSE_PARENTH);
            // <statement>
            tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
            if (tokn.TokenType == TokenType.OPEN_BRACE) self.advance();
            // parse statement
            const statementId = self.uuid.getUid();
            const statement = try self.parseStatement();
            try self.ast.appendStmnt(statementId, statement);
            // Skip if close brace
            tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
            if (tokn.TokenType == TokenType.CLOSE_BRACE) self.advance();

            // Else? including else-if
            var elseStatementId: ?StatementId = null;
            const tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
            if (tokn.tokenType == TokenType.ELSE_KEYW) {
                self.advance();
                tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
                elseStatementId = self.uuid.getUid();

                // ELSE or ELSE-IF basically
                if (tokn.TokenType == TokenType.OPEN_BRACE) {
                    self.advance();
                    const stmnt = try self.parseStatement();
                    try self.expectAndAdvance(TokenType.CLOSE_BRACE);
                    try self.ast.appendStmnt(elseStatementId, stmnt);
                } else if (tokenType.TokenType == TokenType.IF_KEYW) {
                    const stmnt = try self.parseStatement();
                    try self.ast.appendStmnt(elseStatementId, stmnt);
                }
            }

            // Return if Statement
            return .{ .IfStatement = .{ .cond = condId, .statement = statementId, .elseStatement = elseStatementId } };
        } else if (tokn.tokenType == TokenType.SEMICOLON) {
            self.advance();
            return Statement.Null;
        } else {
            const expr = try self.parseExpression(0);
            try self.expectAndAdvance(TokenType.SEMICOLON);
            return Statement{ .Expression = expr };
        }

        return error.ParserNoSuchStatement;
    }

    // factor = <int> | <unop> <fctry> | "(" expr ")"
    // ->
    // <factor> ::= <int> | <identifier> | <unop> <factor> | "(" <exp> ")"
    pub fn parseFactor(self: *Parser) anyerror!Expr {
        const nextToken = self.peekCurrentToken() orelse {
            return error.ParserUnexpectedEOF;
        };

        if (nextToken.tokenType == TokenType.IDENTIFIER) {
            const tok = self.takeToken();
            return Expr{ // Probably?
                .Var = .{
                    .identifier = tok.word,
                },
            };
        } else if (nextToken.tokenType == TokenType.CONSTANT) {
            return Expr{ .Int = try self.parseInteger() };
        } else if (nextToken.tokenType == TokenType.COMPLEMENT_OP or nextToken.tokenType == TokenType.NEGATION_OP or nextToken.tokenType == TokenType.EXCLAMATION_POINT) {
            const operator = try self.parseUnaryOp();
            const innerExpr = try self.parseFactor();
            const uid = self.uuid.getUid();
            try self.ast.appendExpr(uid, innerExpr);
            return Expr{
                .UnaryOp = UnaryOperand{
                    .operator = operator,
                    .expr = uid,
                },
            };
        } else if (nextToken.tokenType == TokenType.OPEN_PARENTH) {
            self.advance();
            const innerExp = try self.parseExpression(0);
            try self.expectAndAdvance(TokenType.CLOSE_PARENTH);
            return innerExp;
        }
        return error.ParserMailFormedExpression;
    }

    // <exp> ::= <int>
    pub fn parseExpression(self: *Parser, minPrec: i32) anyerror!Expr {
        var left = try self.parseFactor();

        while (true) {
            const nextToken = self.peekCurrentToken() orelse break;

            const prec = self.operatorPrecMap.getPrecedenceFor(nextToken.tokenType) orelse break;
            if (prec < minPrec) break;

            if (nextToken.tokenType == TokenType.EQUALS) {
                switch (left) {
                    .Var => {},
                    else => return error.ParserInvalidLvalue,
                }

                self.advance();
                const right = try self.parseExpression(prec);

                const leftId = self.uuid.getUid();
                const rightId = self.uuid.getUid();

                try self.ast.appendExpr(leftId, left);
                try self.ast.appendExpr(rightId, right);

                left = .{
                    .Assignment = .{
                        .leftExpr = leftId,
                        .rightExpr = rightId,
                    },
                };
            } else if (nextToken.tokenType == TokenType.QUESTION_MARK) {
                const middle = try self.parseMiddleConditional();
                const right = try self.parseExpression(prec);

                const leftId = self.uuid.getUid();
                const rightId = self.uuid.getUid();
                const middleId = self.uuid.getUid();

                try self.ast.appendExpr(leftId, left);
                try self.ast.appendExpr(rightId, right);
                try self.ast.appendExpr(middleId, middle);

                left = .{ .Conditional = .{
                    .condition = leftId,
                    .leftExpr = middleId,
                    .rightExpr = rightId,
                } };
            } else {
                const operator = try self.parseBinaryOp();
                const right = try self.parseExpression(prec + 1);

                const leftId = self.uuid.getUid();
                const rightId = self.uuid.getUid();

                try self.ast.appendExpr(leftId, left);
                try self.ast.appendExpr(rightId, right);

                left = .{
                    .BinaryOp = .{
                        .operator = operator,
                        .left = leftId,
                        .right = rightId,
                    },
                };
            }
        }

        return left;
    }

    pub fn isTokenFromBinaryOpFamily(self: *Parser, token: TokenType) bool {
        return self.operatorPrecMap.getPrecedenceFor(token) != null;
    }

    pub fn parseMiddleConditional(self: *Parser) anyerror!Expr {
        self.advance();
        const expr = try self.parseExpression(0);
        try expectAndAdvance(TokenType.COLON);
        return expr;
    }

    // BINARY OPS
    // MINUS_SIGN,
    // PLUS_SIGN, // +
    // ASTERISK, // *
    // FORWARD_SLASH, // /
    // PERCENT_SIGN, // %
    pub fn parseBinaryOp(self: *Parser) !BinaryOperator {
        const op = self.peekCurrentToken();
        self.advance();

        switch (op.?.tokenType) {
            .NEGATION_OP => {
                return BinaryOperator.Subtract;
            },
            .PLUS_SIGN => {
                return BinaryOperator.Add;
            },
            .ASTERISK => {
                return BinaryOperator.Multiply;
            },
            .FORWARD_SLASH => {
                return BinaryOperator.Divide;
            },
            .PERCENT_SIGN => {
                return BinaryOperator.Remainder;
            },
            .EXCLAMATION_POINT => {
                return BinaryOperator.Equal;
            },
            .LOGICAL_EQUALS => {
                return BinaryOperator.Equal;
            },
            .EQUALS => {
                return BinaryOperator.Equal;
            },
            .NOT_EQUALS => {
                return BinaryOperator.NotEqual;
            },
            .AMPERSANDS => {
                return BinaryOperator.And;
            },
            .TWO_VERTICAL_BARS => {
                return BinaryOperator.Or;
            },
            .LESS_THAN => {
                return BinaryOperator.LessThan;
            },
            .GREATER_THAN => {
                return BinaryOperator.GreaterThan;
            },
            .LESS_THAN_OR_EQUAL => {
                return BinaryOperator.LessOrEqual;
            },
            .GREATER_THAN_OR_EQUAL => {
                return BinaryOperator.GreaterOrEqual;
            },
            else => {
                std.debug.print("[ParserError] {any}", .{op});
                return error.ParserErrorDuringBinaryOperatorParsing;
            },
        }
    }

    pub fn parseUnaryOp(self: *Parser) !UnaryOperator {
        const op = self.peekCurrentToken();
        self.advance();

        switch (op.?.tokenType) {
            .COMPLEMENT_OP => {
                return UnaryOperator.COMPLEMENT;
            },
            .NEGATION_OP => {
                return UnaryOperator.NEGATE;
            },
            .EXCLAMATION_POINT => {
                return UnaryOperator.NOT;
            },
            else => {
                return error.ParserErrorDuringUnaryOperatorParsing;
            },
        }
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
