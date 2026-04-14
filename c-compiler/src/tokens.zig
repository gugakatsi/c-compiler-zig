const regex = @import("mvzr");

pub const TOKENS = enum {
    INT_KEYW,
    RETURN_KEYW,
    VOID_KEYW,

    IDENTIFIER,
    CONSTANT,

    SEMICOLON,
    OPEN_PARENTH,
    CLOSE_PARENTH,
    OPEN_BRACE,
    CLOSE_BRACE,
};

pub const TokenHelper = struct {
    pub fn getTokenMatchFor(word: []const u8) TOKENS {
        _ = word;
    }

    pub fn isIdentifier() regex.Match {}

    pub fn isIntKeyW() bool {}

    pub fn isReturnKeyW() bool {}

    pub fn isVoidKeyW() bool {}

    pub fn isContstant() bool {}

    pub fn isSemicolon() bool {}

    pub fn isOpenParenth() bool {}

    pub fn isCloseParenth() bool {}
};
