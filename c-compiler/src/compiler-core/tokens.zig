const std = @import("std");

const regex = @import("./mvzr.zig");

pub const Token = struct {
    tokenType: TOKENS,
    word: []const u8,
};

pub const TOKENS = enum {
    INT_KEYW,
    LONG_KEYW,
    RETURN_KEYW,
    VOID_KEYW,

    // Storage
    STATIC_KEYW,
    EXTERN_KEYW,

    // UNARY OPS
    COMPLEMENT_OP,
    NEGATION_OP,
    DECREMENT_OP,

    // COMMA
    COMMA,

    // LOGICAL AND RELATIONAL
    LOGICAL_EQUALS,
    EQUALS,
    NOT_EQUALS,
    EXCLAMATION_POINT,
    AMPERSANDS,
    TWO_VERTICAL_BARS,
    LESS_THAN,
    GREATER_THAN,
    LESS_THAN_OR_EQUAL,
    GREATER_THAN_OR_EQUAL,

    // IF_ELSE
    IF_KEYW,
    ELSE_KEYW,
    QUESTION_MARK,
    COLON,

    // LOOPS
    DO_KEYW,
    WHILE_KEYW,
    FOR_KEYW,
    BREAK_KEYW,
    CONTINUE_KEYW,

    // BINARY OPS
    MINUS_SIGN,
    PLUS_SIGN, // +
    ASTERISK, // *
    FORWARD_SLASH, // /
    PERCENT_SIGN, // %

    // BITWISE OPS
    BITWISE_AND,
    BITWISE_OR,
    BITWISE_XOR,
    BITWISE_LEFT_SHIFT,
    BITWISE_RIGHT_SHIFT,

    // Standart
    IDENTIFIER,
    CONSTANT,

    SEMICOLON,
    OPEN_PARENTH,
    CLOSE_PARENTH,
    OPEN_BRACE,
    CLOSE_BRACE,
};

// TODO: move to AST as part of parser-ish
pub const OperatorPrecedenceHelper = struct {
    allocator: std.mem.Allocator,
    precMap: std.AutoHashMap(TOKENS, i32) = undefined,

    pub fn init(allocator: std.mem.Allocator) OperatorPrecedenceHelper {
        return .{
            .allocator = allocator,
            .precMap = .init(allocator),
        };
    }

    pub fn deinit(self: *OperatorPrecedenceHelper) void {
        self.precMap.deinit();
    }

    pub fn populatePrecMap(self: *OperatorPrecedenceHelper) !void {
        try self.precMap.put(TOKENS.ASTERISK, 50); // *
        try self.precMap.put(TOKENS.FORWARD_SLASH, 50); // /
        try self.precMap.put(TOKENS.PERCENT_SIGN, 50); // %
        try self.precMap.put(TOKENS.PLUS_SIGN, 45); // +
        try self.precMap.put(TOKENS.NEGATION_OP, 45); // -
        // Logical rltnl
        try self.precMap.put(TOKENS.LESS_THAN, 35); // -
        try self.precMap.put(TOKENS.GREATER_THAN, 35); // -
        try self.precMap.put(TOKENS.LESS_THAN_OR_EQUAL, 35); // -
        try self.precMap.put(TOKENS.GREATER_THAN_OR_EQUAL, 35); // -
        try self.precMap.put(TOKENS.LOGICAL_EQUALS, 30); // -
        try self.precMap.put(TOKENS.NOT_EQUALS, 30); // -
        try self.precMap.put(TOKENS.AMPERSANDS, 10); // -
        try self.precMap.put(TOKENS.TWO_VERTICAL_BARS, 5); // -
        // Quesiton mark
        try self.precMap.put(TOKENS.QUESTION_MARK, 3); // -
        // Equals
        try self.precMap.put(TOKENS.EQUALS, 1); // -
    }

    pub fn getPrecedenceFor(self: *OperatorPrecedenceHelper, operator: TOKENS) ?i32 {
        return self.precMap.get(operator);
    }
};

// FIXME: 1. identifier should not include - etc... smbls
// FIXME: 2.
pub const TokenHelper = struct {
    pub fn getTokenMatchFor(word: []const u8) TOKENS {
        _ = word;
    }

    // Storage Keys
    pub fn isStaticKeyword(word: []const u8) bool {
        return std.mem.eql(u8, word, "static");
    }

    pub fn isExternKeyword(word: []const u8) bool {
        return std.mem.eql(u8, word, "extern");
    }

    // LOOPS KEYWS
    pub fn isDoKeyword(word: []const u8) bool {
        return std.mem.eql(u8, word, "do");
    }

    pub fn isWhileKeyword(word: []const u8) bool {
        return std.mem.eql(u8, word, "while");
    }

    pub fn isForKeyword(word: []const u8) bool {
        return std.mem.eql(u8, word, "for");
    }

    pub fn isBreakKeyword(word: []const u8) bool {
        return std.mem.eql(u8, word, "break");
    }

    pub fn isContinueKeyword(word: []const u8) bool {
        return std.mem.eql(u8, word, "continue");
    }

    // IF KEYWS
    pub fn isIfKeyword(word: []const u8) bool {
        return std.mem.eql(u8, word, "if");
    }

    pub fn isElseKeyword(word: []const u8) bool {
        return std.mem.eql(u8, word, "else");
    }

    pub fn isIdentifier(word: []const u8) ?regex.Match {
        return regex.match(word, "^[a-zA-Z_]\\w*\\b$");
    }

    pub fn isLongKeyW(word: []const u8) bool {
        return std.mem.eql(u8, word, "long");
    }

    pub fn isIntKeyW(word: []const u8) ?regex.Match {
        return regex.match(word, "^int\\b");
    }

    pub fn isReturnKeyW(word: []const u8) ?regex.Match {
        return regex.match(word, "^return\\b");
    }

    pub fn isVoidKeyW(word: []const u8) ?regex.Match {
        return regex.match(word, "^void\\b");
    }

    pub fn isContstant(word: []const u8) ?regex.Match {
        return regex.match(word, "^[0-9]+$");
    }

    pub fn isSemicolon(word: []const u8) ?regex.Match {
        return regex.match(word, "^;$");
    }

    pub fn isOpenParenth(word: []const u8) ?regex.Match {
        return regex.match(word, "^\\($");
    }

    pub fn isCloseParenth(word: []const u8) ?regex.Match {
        return regex.match(word, "^\\)$");
    }

    pub fn isOpenBrace(word: []const u8) ?regex.Match {
        return regex.match(word, "^\\{$");
    }

    pub fn isCloseBrace(word: []const u8) ?regex.Match {
        return regex.match(word, "^\\}$");
    }
};

const testing = std.testing;

fn expectMatched(input: []const u8, m: ?regex.Match) !void {
    if (m == null) {
        std.debug.print("expected match for: '{s}'\n", .{input});
    }
    try testing.expect(m != null);
}

fn expectNotMatched(input: []const u8, m: ?regex.Match) !void {
    if (m != null) {
        std.debug.print("expected no match for: '{s}'\n", .{input});
    }
    try testing.expect(m == null);
}

test "isIntKeyW matches only int" {
    try expectMatched("int", TokenHelper.isIntKeyW("int"));
    try expectNotMatched("integer", TokenHelper.isIntKeyW("integer"));
    try expectNotMatched("intx", TokenHelper.isIntKeyW("intx"));
    try expectNotMatched("xint", TokenHelper.isIntKeyW("xint"));
    try expectNotMatched("return", TokenHelper.isIntKeyW("return"));
}

test "isReturnKeyW matches only return" {
    try expectMatched("return", TokenHelper.isReturnKeyW("return"));
    try expectNotMatched("returnValue", TokenHelper.isReturnKeyW("returnValue"));
    try expectNotMatched("xreturn", TokenHelper.isReturnKeyW("xreturn"));
    try expectNotMatched("int", TokenHelper.isReturnKeyW("int"));
}

test "isVoidKeyW matches only void" {
    try expectMatched("void", TokenHelper.isVoidKeyW("void"));
    try expectNotMatched("voided", TokenHelper.isVoidKeyW("voided"));
    try expectNotMatched("xvoid", TokenHelper.isVoidKeyW("xvoid"));
    try expectNotMatched("int", TokenHelper.isVoidKeyW("int"));
}

test "isIdentifier matches valid identifiers" {
    try expectMatched("a", TokenHelper.isIdentifier("a"));
    try expectMatched("_a", TokenHelper.isIdentifier("_a"));
    try expectMatched("main", TokenHelper.isIdentifier("main"));
    try expectMatched("hello123", TokenHelper.isIdentifier("hello123"));
    try expectMatched("_tmp99", TokenHelper.isIdentifier("_tmp99"));
}

// TODO: should regex include anti int and stuff? or not
test "isIdentifier rejects invalid identifiers" {
    try expectNotMatched("123abc", TokenHelper.isIdentifier("123abc"));
    try expectNotMatched("9", TokenHelper.isIdentifier("9"));
    // try expectNotMatched("int", TokenHelper.isIdentifier("int"));
    // try expectNotMatched("return", TokenHelper.isIdentifier("return"));
    // try expectNotMatched("void", TokenHelper.isIdentifier("void"));
    try expectNotMatched("a-b", TokenHelper.isIdentifier("a-b"));
    try expectNotMatched("", TokenHelper.isIdentifier(""));
}

test "isContstant matches integer constants" {
    try expectMatched("0", TokenHelper.isContstant("0"));
    try expectMatched("1", TokenHelper.isContstant("1"));
    try expectMatched("42", TokenHelper.isContstant("42"));
    try expectMatched("999999", TokenHelper.isContstant("999999"));
}

test "isContstant rejects non constants" {
    try expectNotMatched("int", TokenHelper.isContstant("int"));
    try expectNotMatched("abc", TokenHelper.isContstant("abc"));
    try expectNotMatched("12abc", TokenHelper.isContstant("12abc"));
    try expectNotMatched("abc12", TokenHelper.isContstant("abc12"));
    try expectNotMatched("", TokenHelper.isContstant(""));
}

test "isSemicolon" {
    try expectMatched(";", TokenHelper.isSemicolon(";"));
    try expectNotMatched(";;", TokenHelper.isSemicolon(";;"));
    try expectNotMatched(":", TokenHelper.isSemicolon(":"));
    try expectNotMatched("", TokenHelper.isSemicolon(""));
}

test "isOpenParenth" {
    try expectMatched("(", TokenHelper.isOpenParenth("("));
    try expectNotMatched(")", TokenHelper.isOpenParenth(")"));
    try expectNotMatched("((", TokenHelper.isOpenParenth("(("));
    try expectNotMatched("", TokenHelper.isOpenParenth(""));
}

test "isCloseParenth" {
    try expectMatched(")", TokenHelper.isCloseParenth(")"));
    try expectNotMatched("(", TokenHelper.isCloseParenth("("));
    try expectNotMatched("))", TokenHelper.isCloseParenth("))"));
    try expectNotMatched("", TokenHelper.isCloseParenth(""));
}

test "isOpenBrace" {
    try expectMatched("{", TokenHelper.isOpenBrace("{"));
    try expectNotMatched("}", TokenHelper.isOpenBrace("}"));
    try expectNotMatched("{{", TokenHelper.isOpenBrace("{{"));
    try expectNotMatched("", TokenHelper.isOpenBrace(""));
}

test "isCloseBrace" {
    try expectMatched("}", TokenHelper.isCloseBrace("}"));
    try expectNotMatched("{", TokenHelper.isCloseBrace("{"));
    try expectNotMatched("}}", TokenHelper.isCloseBrace("}}"));
    try expectNotMatched("", TokenHelper.isCloseBrace(""));
}
