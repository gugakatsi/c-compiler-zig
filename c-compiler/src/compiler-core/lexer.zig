const std = @import("std");

const fsHelper = @import("utilities").fsHelperLegacy;
const tokens_mod = @import("./tokens.zig");

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;
const TokenHelper = tokens_mod.TokenHelper;

pub const Lexer = struct {
    allocator: std.mem.Allocator,

    inputFileName: []const u8,
    outputFileName: []const u8,

    inputContent: []const u8,
    inputCursor: usize,
    tokens: std.ArrayList(Token),
    tokenCursor: usize,

    pub fn init(
        allocator: std.mem.Allocator,
        io: std.Io,
        inputFileName: []const u8,
        outputFileName: []const u8,
    ) !Lexer {
        return .{
            .allocator = allocator,
            .inputFileName = inputFileName,
            .outputFileName = outputFileName,
            .inputContent = try fsHelper.readDataFromFile(io, inputFileName, allocator),
            .inputCursor = 0,
            .tokens = std.ArrayList(Token).empty,
            .tokenCursor = 0,
        };
    }

    pub fn deinit(self: *Lexer) void {
        self.tokens.deinit(self.allocator);
        self.allocator.free(self.inputContent);
    }

    pub fn reset(self: *Lexer) void {
        self.inputCursor = 0;
        self.tokenCursor = 0;
        self.tokens.clearRetainingCapacity();
    }

    pub fn tokenize(self: *Lexer) !void {
        self.reset();

        while (true) {
            self.skipWhiteSpace();

            const c = self.peek() orelse break;

            const token = if (isAlpha(c))
                self.identifierOrKeyword()
            else if (isDigit(c))
                try self.constantNumber()
            else switch (c) {
                ';' => blk: {
                    self.advance();
                    break :blk Token{
                        .tokenType = .SEMICOLON,
                        .word = ";",
                    };
                },
                '(' => blk: {
                    self.advance();
                    break :blk Token{
                        .tokenType = .OPEN_PARENTH,
                        .word = "(",
                    };
                },
                ')' => blk: {
                    self.advance();
                    break :blk Token{
                        .tokenType = .CLOSE_PARENTH,
                        .word = ")",
                    };
                },
                '{' => blk: {
                    self.advance();
                    break :blk Token{
                        .tokenType = .OPEN_BRACE,
                        .word = "{",
                    };
                },
                '}' => blk: {
                    self.advance();
                    break :blk Token{
                        .tokenType = .CLOSE_BRACE,
                        .word = "}",
                    };
                },
                ',' => self.commaFamily(),
                ':' => self.colonFamily(),
                '?' => self.questionFamily(),
                '=' => self.equalsFamily(),
                // UNARY OPS
                '~' => self.complementOp(),
                '-' => try self.negateOpFamily(),
                // BINARY OPS
                '+' => try self.plusOpFamily(),
                '/' => self.forwardSlashFamily(),
                '*' => self.asteriskFamily(),
                '%' => self.remainderFamily(),
                // LOGICAL and RELATION OPS
                '!' => self.exclamationFamily(),
                '&' => self.ampersandsFamily(),
                '|' => self.verticalBarFamily(),
                '>' => self.graeterThanFamily(),
                '<' => self.lessThanFamily(),
                // BITWISE OPS
                '^' => self.xorFamily(),
                else => {
                    std.debug.print("[LEXER ERROR] invalid char: '{c}' in file: {s} \n", .{ c, self.inputFileName });
                    return error.LexerInvalidCharacterInCode;
                },
            };

            try self.tokens.append(self.allocator, token);
        }
    }

    pub fn peek(self: *Lexer) ?u8 {
        if (self.inputCursor >= self.inputContent.len) return null;
        return self.inputContent[self.inputCursor];
    }

    pub fn peekN(self: *Lexer, n: usize) ?u8 {
        const idx = self.inputCursor + n;
        if (idx >= self.inputContent.len) return null;
        return self.inputContent[idx];
    }

    pub fn takeToken(self: *Lexer) u8 {
        return self.inputContent[self.inputCursor];
    }

    pub fn advance(self: *Lexer) void {
        if (self.inputCursor < self.inputContent.len) {
            self.inputCursor += 1;
        }
    }

    pub fn skipWhiteSpace(self: *Lexer) void {
        while (self.peek()) |c| {
            if (c == ' ' or c == '\n' or c == '\t' or c == '\r') {
                self.advance();
            } else {
                break;
            }
        }
    }

    pub fn tokenType(self: *Lexer, word: []const u8) !TokenType {
        _ = self;

        if (TokenHelper.isIntKeyW(word) != null) return .INT_KEYW;
        if (TokenHelper.isVoidKeyW(word) != null) return .VOID_KEYW;
        if (TokenHelper.isReturnKeyW(word) != null) return .RETURN_KEYW;
        if (TokenHelper.isContstant(word) != null) return .CONSTANT;
        if (TokenHelper.isSemicolon(word) != null) return .SEMICOLON;
        if (TokenHelper.isOpenParenth(word) != null) return .OPEN_PARENTH;
        if (TokenHelper.isCloseParenth(word) != null) return .CLOSE_PARENTH;
        if (TokenHelper.isOpenBrace(word) != null) return .OPEN_BRACE;
        if (TokenHelper.isCloseBrace(word) != null) return .CLOSE_BRACE;
        if (TokenHelper.isIdentifier(word) != null) return .IDENTIFIER;

        std.debug.print("ERROR NO TOKEN TYPE FOR {s}\n", .{word});
        return error.LexerNoTokenTypeForWord;
    }

    pub fn isAlpha(c: u8) bool {
        return (c >= 'a' and c <= 'z') or
            (c >= 'A' and c <= 'Z') or
            c == '_';
    }

    pub fn isDigit(c: u8) bool {
        return c >= '0' and c <= '9';
    }

    pub fn isAlphaNum(c: u8) bool {
        return isAlpha(c) or isDigit(c);
    }

    pub fn identifierOrKeyword(self: *Lexer) Token {
        const start = self.inputCursor;

        while (self.peek()) |c| {
            if (!isAlphaNum(c)) break;
            self.advance();
        }

        const word = self.inputContent[start..self.inputCursor];

        // Storage
        if (TokenHelper.isStaticKeyword(word)) {
            return .{ .tokenType = .STATIC_KEYW, .word = word };
        }
        if (TokenHelper.isExternKeyword(word)) {
            return .{ .tokenType = .EXTERN_KEYW, .word = word };
        }

        if (TokenHelper.isIntKeyW(word) != null) {
            return .{ .tokenType = .INT_KEYW, .word = word };
        }
        if (TokenHelper.isLongKeyW(word)) {
            return .{ .tokenType = .LONG_KEYW, .word = word };
        }
        if (TokenHelper.isVoidKeyW(word) != null) {
            return .{ .tokenType = .VOID_KEYW, .word = word };
        }
        if (TokenHelper.isReturnKeyW(word) != null) {
            return .{ .tokenType = .RETURN_KEYW, .word = word };
        }

        // IF
        if (TokenHelper.isIfKeyword(word)) {
            return .{ .tokenType = .IF_KEYW, .word = word };
        }
        if (TokenHelper.isElseKeyword(word)) {
            return .{ .tokenType = .ELSE_KEYW, .word = word };
        }

        // LOOPS
        if (TokenHelper.isDoKeyword(word)) {
            return .{ .tokenType = .DO_KEYW, .word = word };
        }
        if (TokenHelper.isWhileKeyword(word)) {
            return .{ .tokenType = .WHILE_KEYW, .word = word };
        }
        if (TokenHelper.isForKeyword(word)) {
            return .{ .tokenType = .FOR_KEYW, .word = word };
        }
        if (TokenHelper.isBreakKeyword(word)) {
            return .{ .tokenType = .BREAK_KEYW, .word = word };
        }
        if (TokenHelper.isContinueKeyword(word)) {
            return .{ .tokenType = .CONTINUE_KEYW, .word = word };
        }

        return .{
            .tokenType = .IDENTIFIER,
            .word = word,
        };
    }

    pub fn constantNumber(self: *Lexer) !Token {
        const start = self.inputCursor;

        while (self.peek()) |c| {
            if (!isDigit(c)) break;
            self.advance();
        }

        if (self.peek()) |c| {
            if (c == 'l' or c == 'L') {
                self.advance();
            }
        }

        if (self.peek()) |c| {
            if (isAlphaNum(c)) {
                return error.LexerInvalidConstant;
            }
        }

        return .{
            .tokenType = .CONSTANT,
            .word = self.inputContent[start..self.inputCursor],
        };
    }

    pub fn colonFamily(self: *Lexer) Token {
        self.advance();
        return .{
            .tokenType = .COLON,
            .word = ":",
        };
    }

    pub fn commaFamily(self: *Lexer) Token {
        self.advance();
        return .{
            .tokenType = .COMMA,
            .word = ",",
        };
    }

    pub fn questionFamily(self: *Lexer) Token {
        self.advance();
        return .{
            .tokenType = .QUESTION_MARK,
            .word = "?",
        };
    }

    pub fn equalsFamily(self: *Lexer) Token {
        const start = self.inputCursor;
        self.advance(); // consume first '='

        if (self.peek()) |c| {
            if (c == '=') {
                self.advance();
                return .{
                    .tokenType = .LOGICAL_EQUALS,
                    .word = self.inputContent[start..self.inputCursor],
                };
            }
        }

        return .{
            .tokenType = .EQUALS,
            .word = self.inputContent[start..self.inputCursor],
        };
    }

    // ! not operator
    pub fn exclamationFamily(self: *Lexer) Token {
        const start = self.inputCursor;
        self.advance();

        if (self.peek()) |c| {
            if (c == '=') {
                self.advance();
                return .{
                    .tokenType = .NOT_EQUALS,
                    .word = self.inputContent[start..self.inputCursor],
                };
            }
        }

        return .{
            .tokenType = .EXCLAMATION_POINT,
            .word = "!",
        };
    }

    pub fn ampersandsFamily(self: *Lexer) Token {
        const start = self.inputCursor;
        self.advance(); // consume first '='

        if (self.peek()) |c| {
            if (c == '&') {
                self.advance();
                return .{
                    .tokenType = .AMPERSANDS,
                    .word = self.inputContent[start..self.inputCursor],
                };
            }
        }

        return .{
            .tokenType = .BITWISE_AND,
            .word = self.inputContent[start..self.inputCursor],
        };
    }

    pub fn verticalBarFamily(self: *Lexer) Token {
        const start = self.inputCursor;
        self.advance(); // consume first '='

        if (self.peek()) |c| {
            if (c == '|') {
                self.advance();
                return .{
                    .tokenType = .TWO_VERTICAL_BARS,
                    .word = self.inputContent[start..self.inputCursor],
                };
            }
        }

        return .{
            .tokenType = .BITWISE_OR,
            .word = self.inputContent[start..self.inputCursor],
        };
    }

    pub fn graeterThanFamily(self: *Lexer) Token {
        const start = self.inputCursor;
        self.advance(); // consume first '='

        if (self.peek()) |c| {
            if (c == '>') {
                self.advance();
                return .{
                    .tokenType = .BITWISE_RIGHT_SHIFT,
                    .word = self.inputContent[start..self.inputCursor],
                };
            } else if (c == '=') {
                self.advance();
                return .{
                    .tokenType = .GREATER_THAN_OR_EQUAL,
                    .word = self.inputContent[start..self.inputCursor],
                };
            }
        }

        return .{
            .tokenType = .GREATER_THAN,
            .word = self.inputContent[start..self.inputCursor],
        };
    }

    pub fn lessThanFamily(self: *Lexer) Token {
        const start = self.inputCursor;
        self.advance(); // consume first '='

        if (self.peek()) |c| {
            if (c == '<') {
                self.advance();
                return .{
                    .tokenType = .BITWISE_LEFT_SHIFT,
                    .word = self.inputContent[start..self.inputCursor],
                };
            } else if (c == '=') {
                self.advance();
                return .{
                    .tokenType = .LESS_THAN_OR_EQUAL,
                    .word = self.inputContent[start..self.inputCursor],
                };
            }
        }

        return .{
            .tokenType = .LESS_THAN,
            .word = self.inputContent[start..self.inputCursor],
        };
    }

    // BITWISE OPS
    pub fn xorFamily(self: *Lexer) Token {
        self.advance();
        return .{ .tokenType = .BITWISE_XOR, .word = "^" };
    }

    // Unary OPS
    pub fn complementOp(self: *Lexer) Token {
        self.advance();

        return .{
            .tokenType = .COMPLEMENT_OP,
            .word = "~",
        };
    }

    pub fn negateOpFamily(self: *Lexer) !Token {
        if (self.peekN(1)) |nextTok| {
            if (nextTok == '-') return error.LexerDecrementOpNotSupportedCurrently;
        }

        self.advance();

        return .{
            .tokenType = .NEGATION_OP,
            .word = "-",
        };
    }

    // Binary OPS
    pub fn plusOpFamily(self: *Lexer) !Token {
        if (self.peekN(1)) |nextTok| {
            if (nextTok == '+') return error.LexerIncrementOpNotSupportedCurrently;
        }

        self.advance();

        return .{
            .tokenType = .PLUS_SIGN,
            .word = "+",
        };
    }

    pub fn forwardSlashFamily(self: *Lexer) Token {
        // if (self.peekN(1)) |nextTok| {
        //     if (nextTok == '+') return error.LexerIncrementOpNotSupportedCurrently;
        // }
        self.advance();

        return .{
            .tokenType = .FORWARD_SLASH,
            .word = "/",
        };
    }

    pub fn asteriskFamily(self: *Lexer) Token {
        self.advance();

        return .{
            .tokenType = .ASTERISK,
            .word = "*",
        };
    }

    pub fn remainderFamily(self: *Lexer) Token {
        self.advance();

        return .{
            .tokenType = .PERCENT_SIGN,
            .word = "%",
        };
    }

    // Logical and relational OPS

    pub fn nextToken(self: *Lexer) ?Token {
        if (self.tokenCursor >= self.tokens.items.len) return null;
        const token = self.tokens.items[self.tokenCursor];
        self.tokenCursor += 1;
        return token;
    }
};
