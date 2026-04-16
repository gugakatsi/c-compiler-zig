const std = @import("std");

const fsHelper = @import("./fs-helper.zig");
const tokens_mod = @import("./tokens.zig");

const trees = @import("./ast");
const Tree = trees.Tree;
const Funciton = trees.Funciton;
const Statement = trees.Statement;
const ReturnStatement = trees.ReturnStatement;
const Expr = trees.Expr;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;
const TokenHelper = tokens_mod.TokenHelper;

pub const Parser = struct {
    tokens: []Token,
    tokenCursor: usize = 0,

    ast: Tree,

    pub fn init(self: *Parser) void {}

    pub fn deinit(self: *Parser) void {}

    pub fn parse(self: *Parser) void {}

    pub fn parseFunction(self: *Parser) void {}

    pub fn parseStatement(self: *Parser) void {}

    pub fn parseExpression(self: *Parser) void {}

    pub fn parseInteger(self: *Parser) void {}

    pub fn expect(self: *Parser) void {}
};
