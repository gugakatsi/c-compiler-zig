const std = @import("std");

const utilities = @import("utilities");
const tokens_mod = @import("./tokens.zig");
const trees = @import("./ast.zig");

const Tree = trees.Tree;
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
const ExprId = trees.ExprId;
const ForInit = trees.ForInit;
const FunctionParam = trees.FunctionParam;
const Block = trees.Block;
const FunctionCall = trees.FunctionCall;
const FunctionDeclaration = trees.FunctionDeclaration;
const VariableDeclaration = trees.VariableDeclaration;
const VariableType = trees.VariableType;
const StorageClass = trees.StorageClass;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

const UuidGen = utilities.uuid.UUID;

// exp = Constant(int) | Unary(unary_operator, exp)
// unary_operator = Complement | Negate

// Grammar: <exp> ::= <int> | <unop> <exp> | "(" <exp> ")"
// <unop> ::= "-" | "~"
pub const TypeAndStorageClass = struct {
    varType: VariableType,
    storageClass: ?StorageClass = null,
};

const Specifiers = union(enum) {
    VariableType: VariableType,
    StorageClass: StorageClass,
};

pub const Parser = struct {
    allocator: std.mem.Allocator,
    tokens: []const Token,
    tokenCursor: usize = 0,
    ast: Tree,

    // blockItems
    blockItems: std.ArrayList(BlockItem) = .empty,

    uuid: UuidGen,

    pub fn init(allocator: std.mem.Allocator, tokens: []const Token) Parser {
        return .{
            .allocator = allocator,
            .tokens = tokens,
            .tokenCursor = 0,
            .ast = Tree.init(allocator),
            .blockItems = .empty,
            .uuid = .{},
        };
    }
    pub fn deinit(self: *Parser) void {
        self.ast.deinit();
        self.blockItems.deinit(self.allocator);
    }

    pub fn parse(self: *Parser) !void {
        while (self.peekCurrentToken() != null) {
            const declaration = try self.parseTopLevelDeclaration();
            try self.ast.appendDeclaration(declaration);
        }
    }

    // <declaration> ::= <variable-declaration> | <function-declaration>
    // <variable-declaration>
    // <function-declaration>
    pub fn parseTopLevelDeclaration(self: *Parser) !Declaration {
        const specifiers = try self.parseSpecifiers();
        defer self.allocator.free(specifiers);
        const typeAndStorage = try self.parseTypeAndStorageClass(specifiers);
        try self.expect(TokenType.IDENTIFIER);
        const identifier = self.takeToken();
        const tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;

        if (tokn.tokenType == TokenType.OPEN_PARENTH) {
            const fun = try self.parseFunctionFromMiddleTopLevel(identifier.word, typeAndStorage);
            return .{ .FuncDecl = fun };
        }

        var initExprId: ?ExprId = null;
        if (tokn.tokenType == TokenType.EQUALS) {
            try self.expectAndAdvance(TokenType.EQUALS);
            const initExpr = try self.parseExpression(0);
            const id = self.uuid.getUid();
            try self.ast.appendExpr(id, initExpr);
            initExprId = id;
        }
        try self.expectAndAdvance(TokenType.SEMICOLON);

        return .{ .VarDecl = .{ .identifier = identifier.word, .storageClass = typeAndStorage.storageClass, .init = initExprId } };
    }

    pub fn parseSpecifiers(self: *Parser) ![]Specifiers {
        var specifiers: std.ArrayList(Specifiers) = .empty;
        defer specifiers.deinit(self.allocator);

        while (self.peekCurrentToken()) |token| {
            const specifier: Specifiers = switch (token.tokenType) {
                .INT_KEYW => .{
                    .VariableType = .Int,
                },
                .EXTERN_KEYW => .{
                    .StorageClass = .EXTERN,
                },
                .STATIC_KEYW => .{
                    .StorageClass = .STATIC,
                },
                else => break,
            };

            try specifiers.append(self.allocator, specifier);
            self.advance();
        }

        if (specifiers.items.len == 0) {
            return error.ParserInvalidSpecifiersInDeclaration;
        }

        try self.expect(TokenType.IDENTIFIER);
        return try specifiers.toOwnedSlice(self.allocator);
    }

    pub fn parseTypeAndStorageClass(
        self: *Parser,
        specifiers: []const Specifiers,
    ) !TypeAndStorageClass {
        _ = self;

        var variable_type: ?VariableType = null;
        var storage_class: ?StorageClass = null;

        for (specifiers) |specifier| {
            switch (specifier) {
                .VariableType => |value| {
                    if (variable_type != null) {
                        return error.ParserErrorInvalidTypeSpecifier;
                    }

                    variable_type = value;
                },

                .StorageClass => |value| {
                    if (storage_class != null) {
                        return error.ParserErrorInvalidStorageClass;
                    }

                    storage_class = value;
                },
            }
        }

        return .{
            .varType = variable_type orelse
                return error.ParserErrorInvalidTypeSpecifier,
            .storageClass = storage_class,
        };
    }

    // <function> ::= "int" <identifier> "(" "void" ")" "{" <statement> "}"
    // ->
    // <function> ::= "int" <identifier> "(" "void" ")" "{" { <block-item> } "}"
    pub fn parseFunction(self: *Parser) !FunctionDeclaration {
        try self.expect(TokenType.INT_KEYW);
        _ = self.takeToken();

        try self.expect(TokenType.IDENTIFIER);
        const identifier = self.takeToken();

        try self.expectAndAdvance(TokenType.OPEN_PARENTH);
        const params = try self.parseFunctionParams();
        try self.expectAndAdvance(TokenType.CLOSE_PARENTH);

        // Parse declaration if ; so no body
        const tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
        if (tokn.tokenType == TokenType.SEMICOLON) {
            self.advance();
            return FunctionDeclaration{ .identifier = identifier.word, .params = params };
        }
        // Parse funciton body if no ;
        const body = try self.parseFunctionBody();

        return FunctionDeclaration{ .identifier = identifier.word, .params = params, .body = body };
    }

    pub fn parseFunctionFromMiddleTopLevel(self: *Parser, identifier: []const u8, typeAndStorage: TypeAndStorageClass) !FunctionDeclaration {
        try self.expectAndAdvance(TokenType.OPEN_PARENTH);
        const params = try self.parseFunctionParams();
        errdefer self.allocator.free(params);
        try self.expectAndAdvance(TokenType.CLOSE_PARENTH);

        const tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
        if (tokn.tokenType == TokenType.SEMICOLON) {
            self.advance();
            return FunctionDeclaration{ .identifier = identifier, .params = params, .storageClass = typeAndStorage.storageClass };
        }
        // Parse funciton body if no ;
        const body = try self.parseFunctionBody();

        return FunctionDeclaration{ .identifier = identifier, .params = params, .body = body, .storageClass = typeAndStorage.storageClass };
    }

    pub fn parseFunctionFromMiddleInBlockLevel(self: *Parser, identifier: []const u8, typeAndStorage: TypeAndStorageClass) !FunctionDeclaration {
        try self.expectAndAdvance(TokenType.OPEN_PARENTH);
        const params = try self.parseFunctionParams();
        errdefer self.allocator.free(params);
        try self.expectAndAdvance(TokenType.CLOSE_PARENTH);

        try self.expectAndAdvance(TokenType.SEMICOLON);
        return FunctionDeclaration{ .identifier = identifier, .params = params, .storageClass = typeAndStorage.storageClass };
    }

    pub fn parseFunctionBody(self: *Parser) !Block {
        try self.expectAndAdvance(TokenType.OPEN_BRACE);

        var items: std.ArrayList(BlockItem) = .empty;
        defer items.deinit(self.allocator);
        while (true) {
            const tok = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
            if (tok.tokenType == TokenType.CLOSE_BRACE) break;

            const nextBlockItem = try self.parseBlockItem();
            try items.append(self.allocator, nextBlockItem);
        }
        try self.expectAndAdvance(TokenType.CLOSE_BRACE);

        return .{ .items = try items.toOwnedSlice(self.allocator) };
    }

    pub fn parseFunctionParams(self: *Parser) ![]FunctionParam {
        var tok = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;

        var items: std.ArrayList(FunctionParam) = .empty;
        defer items.deinit(self.allocator);

        // Void keyw only
        if (tok.tokenType == TokenType.VOID_KEYW) {
            self.advance();
            try items.append(self.allocator, .{ .variableType = .Void, .identifier = "" });
            return items.toOwnedSlice(self.allocator);
        }

        // Params
        while (tok.tokenType != TokenType.CLOSE_PARENTH) {
            try self.expectAndAdvance(TokenType.INT_KEYW);
            try self.expect(TokenType.IDENTIFIER);
            const identifier = self.takeToken();
            try items.append(self.allocator, .{ .variableType = .Int, .identifier = identifier.word });

            tok = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
            if (tok.tokenType != TokenType.CLOSE_PARENTH) {
                try self.expectAndAdvance(TokenType.COMMA);
            }
        }

        return items.toOwnedSlice(self.allocator);
    }

    pub fn parseFunctionCall(self: *Parser) !FunctionCall {
        try self.expect(TokenType.IDENTIFIER);
        const identifier = self.takeToken();
        try self.expectAndAdvance(TokenType.OPEN_PARENTH);
        const args = try self.parseFunctionArgs();
        errdefer if (args) |ids| self.allocator.free(ids);
        try self.expectAndAdvance(TokenType.CLOSE_PARENTH);
        // try self.expectAndAdvance(TokenType.SEMICOLON);
        return .{ .identifier = identifier.word, .args = args };
    }

    pub fn parseFunctionArgs(self: *Parser) !?[]ExprId {
        var tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
        if (tokn.tokenType == TokenType.CLOSE_PARENTH) {
            return null;
        }

        var items: std.ArrayList(ExprId) = .empty;
        defer items.deinit(self.allocator);
        while (tokn.tokenType != TokenType.CLOSE_PARENTH) {
            const expr = try self.parseExpression(0);
            const exprId = self.uuid.getUid();

            try self.ast.appendExpr(exprId, expr);
            try items.append(self.allocator, exprId);

            tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
            if (tokn.tokenType != TokenType.CLOSE_PARENTH) {
                try self.expectAndAdvance(TokenType.COMMA);
            }
        }

        return try items.toOwnedSlice(self.allocator);
    }

    fn isDeclarationSpecifier(token_type: TokenType) bool {
        return switch (token_type) {
            .INT_KEYW,
            .STATIC_KEYW,
            .EXTERN_KEYW,
            => true,

            else => false,
        };
    }

    pub fn parseBlockItem(self: *Parser) !BlockItem {
        const tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
        if (isDeclarationSpecifier(tokn.tokenType)) {
            const declarationExpr = try self.parseDeclaration(0);
            // try self.expectAndAdvance(TokenType.SEMICOLON);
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
        // try self.expectAndAdvance(TokenType.INT_KEYW);
        const specifiers = try self.parseSpecifiers();
        defer self.allocator.free(specifiers);
        const typeAndStorageClass = try self.parseTypeAndStorageClass(specifiers);

        try self.expect(TokenType.IDENTIFIER);
        const name = self.takeToken();

        const next = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;

        if (next.tokenType == TokenType.SEMICOLON) {
            self.advance();
            return .{ .VarDecl = .{ .identifier = name.word, .storageClass = typeAndStorageClass.storageClass } };
        }

        // FIXME?
        if (next.tokenType == TokenType.OPEN_PARENTH) {
            const funDecl = try self.parseFunctionFromMiddleInBlockLevel(name.word, typeAndStorageClass);
            return .{
                .FuncDecl = funDecl,
            };
        }

        try self.expectAndAdvance(TokenType.EQUALS);
        const initExpr = try self.parseExpression(minPrec);
        try self.expectAndAdvance(TokenType.SEMICOLON);
        const uid = self.uuid.getUid();
        try self.ast.appendExpr(uid, initExpr);

        return .{ .VarDecl = .{
            .identifier = name.word,
            .storageClass = typeAndStorageClass.storageClass,
            .init = uid,
        } };
    }

    // <statement> ::= "return" <exp> ";"
    pub fn parseStatement(self: *Parser) anyerror!Statement {
        const tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;

        if (tokn.tokenType == .OPEN_BRACE) {
            try self.expectAndAdvance(TokenType.OPEN_BRACE);
            var items: std.ArrayList(BlockItem) = .empty;
            defer items.deinit(self.allocator);

            while (true) {
                const tok = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
                if (tok.tokenType == TokenType.CLOSE_BRACE) break;
                const item = try self.parseBlockItem();
                try items.append(self.allocator, item);
            }

            try self.expectAndAdvance(TokenType.CLOSE_BRACE);

            const blockId = self.uuid.getUid();
            try self.ast.appendBlock(blockId, .{ .items = try items.toOwnedSlice(self.allocator) });

            return .{
                .Compound = .{ .block = blockId },
            };
        } else if (tokn.tokenType == .WHILE_KEYW) {
            // While
            try self.expectAndAdvance(TokenType.WHILE_KEYW);
            try self.expectAndAdvance(TokenType.OPEN_PARENTH);
            const condition = try self.parseExpression(0);
            try self.expectAndAdvance(TokenType.CLOSE_PARENTH);
            const statement = try self.parseStatement();

            const condId = self.uuid.getUid();
            const statementId = self.uuid.getUid();
            try self.ast.appendExpr(condId, condition);
            try self.ast.appendStmnt(statementId, statement);

            return .{ .While = .{ .labelIdentifier = "while", .condition = condId, .body = statementId } };
        } else if (tokn.tokenType == .DO_KEYW) {
            try self.expectAndAdvance(TokenType.DO_KEYW);
            const statement = try self.parseStatement();
            try self.expectAndAdvance(TokenType.WHILE_KEYW);
            try self.expectAndAdvance(TokenType.OPEN_PARENTH);
            const condition = try self.parseExpression(0);
            try self.expectAndAdvance(TokenType.CLOSE_PARENTH);
            try self.expectAndAdvance(TokenType.SEMICOLON);

            const condId = self.uuid.getUid();
            const statementId = self.uuid.getUid();
            try self.ast.appendExpr(condId, condition);
            try self.ast.appendStmnt(statementId, statement);

            return .{ .DoWhile = .{ .condition = condId, .labelIdentifier = "", .body = statementId } };
        } else if (tokn.tokenType == .FOR_KEYW) {
            // For loop
            try self.expectAndAdvance(TokenType.FOR_KEYW);
            try self.expectAndAdvance(TokenType.OPEN_PARENTH);
            const forInit = try self.parseForInit(0); // Or Declaration
            if (forInit == .InitExpr) try self.expectAndAdvance(TokenType.SEMICOLON);
            const expr2Id = try self.parseOptionalExpressionId();
            try self.expectAndAdvance(TokenType.SEMICOLON);
            const expr3Id = try self.parseOptionalExpressionId();
            try self.expectAndAdvance(TokenType.CLOSE_PARENTH);
            const statement = try self.parseStatement();

            const statementId = self.uuid.getUid();
            try self.ast.appendStmnt(statementId, statement); //

            return .{ .For = .{ .labelIdentifier = "for-loop-id", .init = forInit, .condition = expr2Id, .exp = expr3Id, .body = statementId } };
        } else if (tokn.tokenType == .BREAK_KEYW) {
            // Break
            try self.expectAndAdvance(TokenType.BREAK_KEYW);
            try self.expectAndAdvance(TokenType.SEMICOLON);
            return .{ .Break = .{ .labelIdentifier = "labelOfLoop" } };
        } else if (tokn.tokenType == .CONTINUE_KEYW) {
            // Continue
            try self.expectAndAdvance(TokenType.CONTINUE_KEYW);
            try self.expectAndAdvance(TokenType.SEMICOLON);
            return .{ .Continue = .{ .labelIdentifier = "labelOfLoop" } };
        } else if (tokn.tokenType == .RETURN_KEYW) {
            try self.expectAndAdvance(TokenType.RETURN_KEYW);
            const expr = try self.parseExpression(0);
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
            // parse statement
            const statementId = self.uuid.getUid();
            const statement = try self.parseStatement();
            try self.ast.appendStmnt(statementId, statement);

            var elseStatementId: ?StatementId = null;

            if (self.peekCurrentToken()) |next| {
                if (next.tokenType == TokenType.ELSE_KEYW) {
                    self.advance();
                    const elseId = self.uuid.getUid();
                    const elseStmt = try self.parseStatement();
                    try self.ast.appendStmnt(elseId, elseStmt);
                    elseStatementId = elseId;
                }
            }

            // Return if Statement
            return .{ .If = .{ .cond = condId, .thenStatement = statementId, .elseStatement = elseStatementId } };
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
            const nToken = self.peekTokenN(1) orelse {
                return error.ParserUnexpectedEOF;
            };
            if (nToken.tokenType == TokenType.OPEN_PARENTH) {
                const funcCall = try self.parseFunctionCall();
                return Expr{ .FunctionCall = funcCall };
            }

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
    pub fn parseForInit(self: *Parser, minPrec: i32) anyerror!ForInit {
        _ = minPrec;
        const tokn = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
        if (isDeclarationSpecifier(tokn.tokenType)) {
            const declarationExpr = try self.parseDeclaration(0);
            const varDecl = switch (declarationExpr) {
                .VarDecl => |decl| decl,
                .FuncDecl => return error.FunctionDeclarationNotAllowedInForInit,
            };
            return ForInit{ .Declaration = .{
                .decl = varDecl,
            } };
        } else if (tokn.tokenType == TokenType.SEMICOLON) {
            return ForInit{ .InitExpr = .{} };
        } else {
            const expr = try self.parseExpression(0);
            const id = self.uuid.getUid();
            try self.ast.exprStorage.put(id, expr);
            return ForInit{ .InitExpr = .{ .expr = id } };
        }
    }

    pub fn parseOptionalExpressionId(self: *Parser) !?ExprId {
        const tok = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;

        if (tok.tokenType == TokenType.SEMICOLON or tok.tokenType == TokenType.CLOSE_PARENTH) {
            return null;
        }

        const expr = try self.parseExpression(0);
        const id = self.uuid.getUid();
        try self.ast.appendExpr(id, expr);
        return id;
    }

    pub fn parseExpression(self: *Parser, minPrec: i32) anyerror!Expr {
        var left = try self.parseFactor();

        while (true) {
            const nextToken = self.peekCurrentToken() orelse break;

            const prec = precedence(nextToken.tokenType) orelse break;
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

    // The grammar is fixed; no fallible allocation during Parser.init.
    fn precedence(token: TokenType) ?i32 {
        return switch (token) {
            .ASTERISK, .FORWARD_SLASH, .PERCENT_SIGN => 50,
            .PLUS_SIGN, .NEGATION_OP => 45,
            .LESS_THAN, .GREATER_THAN, .LESS_THAN_OR_EQUAL, .GREATER_THAN_OR_EQUAL => 35,
            .LOGICAL_EQUALS, .NOT_EQUALS => 30,
            .AMPERSANDS => 10,
            .TWO_VERTICAL_BARS => 5,
            .QUESTION_MARK => 3,
            .EQUALS => 1,
            else => null,
        };
    }

    pub fn isTokenFromBinaryOpFamily(self: *Parser, token: TokenType) bool {
        _ = self;
        return precedence(token) != null;
    }

    pub fn parseMiddleConditional(self: *Parser) anyerror!Expr {
        self.advance();
        const expr = try self.parseExpression(0);
        try self.expectAndAdvance(TokenType.COLON);
        return expr;
    }

    // BINARY OPS
    // MINUS_SIGN,
    // PLUS_SIGN, // +
    // ASTERISK, // *
    // FORWARD_SLASH, // /
    // PERCENT_SIGN, // %
    pub fn parseBinaryOp(self: *Parser) !BinaryOperator {
        const op = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
        self.advance();

        switch (op.tokenType) {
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
        const op = self.peekCurrentToken() orelse return error.ParserUnexpectedEOF;
        self.advance();

        switch (op.tokenType) {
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
        try self.expect(.CONSTANT);
        const token = self.takeToken();
        const value = try std.fmt.parseInt(i64, token.word, 10);
        return value;
    }

    pub fn peekCurrentToken(self: *Parser) ?Token {
        if (self.tokenCursor >= self.tokens.len) return null;
        return self.tokens[self.tokenCursor];
    }

    pub fn peekTokenN(self: *Parser, n: usize) ?Token {
        if (n >= self.tokens.len - self.tokenCursor) return null;
        const idx = self.tokenCursor + n;
        if (idx >= self.tokens.len) return null;
        return self.tokens[idx];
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
        const actual = self.peekCurrentToken() orelse return null;
        if (actual.tokenType == tokenType) {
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
