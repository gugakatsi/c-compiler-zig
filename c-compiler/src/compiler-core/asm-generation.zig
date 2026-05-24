const std = @import("std");

const tacky = @import("./tacky.zig");

const TackyProgram = tacky.TackyProgram;
const TackyFunction = tacky.TackyFunction;
const TackyInstr = tacky.TackyInstr;
const TackyVal = tacky.TackyVal;
const TackyTempVar = tacky.TackyTempVar;
const TackyUnaryOp = tacky.TackyUnaryOp;
const TackyReturn = tacky.TackyReturn;
const TackyUnaryOperator = tacky.TackyUnaryOperator;
const TackyBinaryOp = tacky.TackyBinaryOp;
const TackyBinaryOperator = tacky.TackyBinaryOperator;

pub const AsmProgram = struct {
    function: AsmFunction,
};

pub const AsmFunction = struct {
    name: []const u8,
    instructions: []AsmInstruction,
};

pub const AsmInstruction = union(enum) {
    Move: AsmMoveInstr,
    Unary: AsmUnary,
    Binary: AsmBinaryOpInstr,
    IDiv: AsmIDivInstr,
    Cdq,
    AllocateStack: AllocateStack,
    Ret: ReturnInstr,

    pub fn toStr(self: *const AsmInstruction, buf: []u8) ![]const u8 {
        return switch (self.*) {
            .Move => |m| m.toStr(buf),
            .Unary => |u| u.toStr(buf),
            .AllocateStack => |a| a.toStr(buf),
            .Ret => |r| r.toStr(),
            else => {
                return "no-str-for-asm-instr";
            },
        };
    }
};

pub const AsmUnary = struct {
    operator: AsmUnaryOperator,
    operand: Operand,

    pub fn toStr(self: *const AsmUnary, buf: []u8) ![]const u8 {
        var op_buf: [32]u8 = undefined;
        const operand_str = try self.operand.toStr(&op_buf);

        return std.fmt.bufPrint(buf, "{s} {s}", .{
            self.operator.toStr(),
            operand_str,
        });
    }
};

pub const AllocateStack = struct {
    bytes: i64,

    pub fn toStr(self: *const AllocateStack, buf: []u8) ![]const u8 {
        return std.fmt.bufPrint(buf, "subq ${d}, %rsp", .{self.bytes});
    }
};

pub const AsmUnaryOperator = enum {
    NEG,
    NOT,

    pub fn toStr(self: AsmUnaryOperator) []const u8 {
        return switch (self) {
            .NEG => "negl",
            .NOT => "notl",
        };
    }
};

pub const AsmMoveInstr = struct {
    from: Operand,
    to: Operand,

    pub fn toStr(self: *const AsmMoveInstr, buf: []u8) ![]const u8 {
        var from_buf: [32]u8 = undefined;
        var to_buf: [32]u8 = undefined;

        const from_str = try self.from.toStr(&from_buf);
        const to_str = try self.to.toStr(&to_buf);

        return std.fmt.bufPrint(buf, "movl {s}, {s}", .{ from_str, to_str });
    }
};

pub const AsmBinaryOpInstr = struct {
    operator: AsmBinaryOperator,
    operand1: Operand,
    operand2: Operand,
};

pub const AsmBinaryOperator = enum {
    ADD,
    SUBSTRACT,
    DIVIDE,
    MULTIPLY,
    REMAINDER,
};

pub const AsmIDivInstr = struct {
    operand: Operand,
};

pub const ReturnInstr = struct {
    pub fn toStr(self: *const ReturnInstr) []const u8 {
        _ = self;
        return "ret";
    }
};

pub const Operand = union(enum) {
    Register: Register,
    Imm: i64,
    Pseudo: PseudoRegister,
    Stack: StackSlot,

    pub fn toStr(self: *const Operand, buf: []u8) ![]const u8 {
        return switch (self.*) {
            .Register => |reg| reg.toStr(),
            .Imm => |value| std.fmt.bufPrint(buf, "${d}", .{value}),
            .Pseudo => |pseudo| pseudo.toStr(),
            .Stack => |stack| stack.toStr(buf),
        };
    }
};

pub const PseudoRegister = struct {
    identifier: []const u8,

    pub fn toStr(self: PseudoRegister) []const u8 {
        return self.identifier;
    }
};

pub const StackSlot = struct {
    offset: i64,

    pub fn toStr(self: StackSlot, buf: []u8) ![]const u8 {
        return std.fmt.bufPrint(buf, "{d}(%rbp)", .{self.offset});
    }
};

pub const Register = enum {
    AX,
    DX,
    R10,
    R11,

    pub fn toStr(self: Register) []const u8 {
        return switch (self) {
            .AX => "%eax",
            .R10 => "%r10d",
            .DX => "%dax",
            .R11 => "%r11d",
        };
    }
};

// program = Program(function_definition)
// function_definition = Function(identifier name, instruction* instructions)
// instruction = Mov(operand src, operand dst)
//   | Unary(unary_operator, operand)
//   | AllocateStack(int)
//   | Ret
// unary_operator = Neg | Not
// operand = Imm(int) | Reg(reg) | Pseudo(identifier) | Stack(int)
// reg = AX | R10

pub const PseudoRegistry = struct {
    current_offset: i64 = 0,

    pub fn nextOffset(self: *PseudoRegistry) i64 {
        self.current_offset -= 4;
        return self.current_offset;
    }

    pub fn resetOffset(self: *PseudoRegistry) void {
        self.current_offset = 0;
    }

    pub fn stackBytesNeeded(self: *PseudoRegistry) i64 {
        return -self.current_offset;
    }
};

pub const AsmGeneration = struct {
    allocator: std.mem.Allocator,

    instructions: std.ArrayList(AsmInstruction) = .empty,
    compiledPassedInstrs: std.ArrayList(AsmInstruction) = .empty,

    pseudoIdRegistry: PseudoRegistry = .{},
    pseudoIdentifiersMap: std.StringHashMap(StackSlot),

    tackyProgram: *const TackyProgram,
    programOutput: ?AsmProgram = null,

    pub fn init(allocator: std.mem.Allocator, tackyProgram: *const TackyProgram) AsmGeneration {
        return .{
            .allocator = allocator,
            .instructions = .empty,
            .compiledPassedInstrs = .empty,
            .pseudoIdentifiersMap = std.StringHashMap(StackSlot).init(allocator),
            .pseudoIdRegistry = .{},
            .tackyProgram = tackyProgram,
            .programOutput = null,
        };
    }

    pub fn deinit(self: *AsmGeneration) void {
        self.instructions.deinit(self.allocator);
        self.compiledPassedInstrs.deinit(self.allocator);
        self.pseudoIdentifiersMap.deinit();

        if (self.programOutput) |program| {
            self.allocator.free(program.function.instructions);
        }
    }

    pub fn build(self: *AsmGeneration) !void {
        const rootFun = self.tackyProgram.function;

        try self.genInstructions(rootFun.body);
        try self.compilerPass();

        const instrs = try self.compiledPassedInstrs.toOwnedSlice(self.allocator);

        self.programOutput = .{
            .function = .{
                .name = rootFun.identifier,
                .instructions = instrs,
            },
        };
    }

    pub fn genInstructions(self: *AsmGeneration, tackyInstrs: []const TackyInstr) !void {
        for (tackyInstrs) |instr| {
            switch (instr) {
                .Return => |ret| try self.genReturn(ret),
                .Unary => |unary| try self.genUnary(unary),
                .BinaryOp => |binary| try self.genBinary(binary),
            }
        }
    }

    pub fn genBinary(self: *AsmGeneration, binary: TackyBinaryOp) !void {
        const operator = self.convertBinaryOperator(binary.operator);
        switch (binary.operator) {
            .DIVIDE => {
                try self.instructions.append(self.allocator, .{
                    .Move = .{
                        .from = self.convertOperand(binary.src1),
                        .to = .{ .Register = .AX },
                    },
                });
                try self.instructions.append(self.allocator, .{.Cdq});
                try self.instructions.append(self.allocator, .{ .IDiv = .{
                    .operand = self.convertOperand(binary.src2),
                } });
                try self.instructions.append(self.allocator, .{
                    .Move = .{ .from = .{ .Register = .AX }, .to = self.convertOperand(binary.dst) },
                });
            },
            .REMAINDER => {
                try self.instructions.append(self.allocator, .{
                    .Move = .{
                        .from = self.convertOperand(binary.src1),
                        .to = .{ .Register = .AX },
                    },
                });
                try self.instructions.append(self.allocator, .{.Cdq});
                try self.instructions.append(self.allocator, .{ .IDiv = .{
                    .operand = self.convertOperand(binary.src2),
                } });
                try self.instructions.append(self.allocator, .{
                    .Move = .{ .from = .{ .Register = .DX }, .to = self.convertOperand(binary.dst) },
                });
            },
            else => {
                // ADD, SUBSTRACT, MULTIPLY
                try self.instructions.append(self.allocator, .{
                    .Move = .{
                        .from = self.convertOperand(binary.src1),
                        .to = self.convertOperand(binary.dst),
                    },
                });
                try self.instructions.append(self.allocator, .{
                    .Binary = .{
                        .operator = operator,
                        .operand1 = self.convertOperand(binary.src2),
                        .operand2 = self.convertOperand(binary.dst),
                    },
                });
            },
        }
    }

    // Mov(val, Reg(AX))
    // Ret
    pub fn genReturn(self: *AsmGeneration, ret: TackyReturn) !void {
        const fromOperand = self.convertOperand(ret.val);

        try self.instructions.append(self.allocator, .{
            .Move = .{
                .from = fromOperand,
                .to = .{ .Register = .AX },
            },
        });

        try self.instructions.append(self.allocator, .{
            .Ret = .{},
        });
    }

    // Mov(src, dst)
    // Unary(unary_operator, dst)
    pub fn genUnary(self: *AsmGeneration, unary: TackyUnaryOp) !void {
        const op = self.convertUnaryOperator(unary.operator);
        const src = self.convertOperand(unary.src);
        const dst = self.convertOperand(unary.dst);

        try self.instructions.append(self.allocator, .{
            .Move = .{
                .from = src,
                .to = dst,
            },
        });

        try self.instructions.append(self.allocator, .{
            .Unary = .{
                .operator = op,
                .operand = dst,
            },
        });
    }

    pub fn convertOperand(self: *AsmGeneration, val: TackyVal) Operand {
        _ = self;
        return switch (val) {
            .Constant => |value| .{ .Imm = value },
            .Var => |value| .{
                .Pseudo = .{
                    .identifier = value.name,
                },
            },
        };
    }

    pub fn convertBinaryOperator(self: *AsmGeneration, binaryOperator: TackyBinaryOperator) AsmBinaryOperator {
        _ = self;
        return switch (binaryOperator) {
            .ADDITION => {
                return AsmBinaryOperator.ADD;
            },
            .SUBSTRACT => {
                return AsmBinaryOperator.SUBSTRACT;
            },
            .MULTIPLY => {
                return AsmBinaryOperator.MULTIPLY;
            },
            .DIVIDE => {
                return AsmBinaryOperator.DIVIDE;
            },
            .REMAINDER => {
                return AsmBinaryOperator.REMAINDER;
            },
        };
    }

    pub fn convertUnaryOperator(self: *AsmGeneration, unaryOperator: TackyUnaryOperator) AsmUnaryOperator {
        _ = self;
        return switch (unaryOperator) {
            .NEGATE => .NEG,
            .COMPLEMENT => .NOT,
        };
    }

    pub fn compilerPass(self: *AsmGeneration) !void {
        self.compiledPassedInstrs.clearRetainingCapacity();

        const stack_instr_index = self.compiledPassedInstrs.items.len;
        try self.compiledPassedInstrs.append(self.allocator, .{
            .AllocateStack = .{ .bytes = 0 },
        });

        for (self.instructions.items) |asmInstr| {
            const fixedPseudo = try self.fixPseudoRegisters(asmInstr);
            try self.fixInvalidMoveInstr(fixedPseudo);
        }

        self.compiledPassedInstrs.items[stack_instr_index] = .{
            .AllocateStack = .{
                .bytes = self.pseudoIdRegistry.stackBytesNeeded(),
            },
        };
    }

    pub fn fixBinaryOpInstr(self: *AsmGeneration, instr: AsmInstruction) !void {
        switch (instr) {
            .IDiv => {
                const operandIsConst = switch (instr.IDiv.operand) {
                    .Imm => true,
                    else => false,
                };
                if (operandIsConst) {
                    try self.instructions.append(self.allocator, .{
                        .Move = .{
                            .from = self.convertOperand(instr.IDiv.operand),
                            .to = .{ .Register = .R10 },
                        },
                    });
                    try self.instructions.append(self.allocator, .{
                        .IDiv = .{
                            .operand = .{ Register = .R10 },
                        },
                    });
                }
            },
            .BinaryOp => |binaryInstr| {
                const from_is_stack = switch (binaryInstr.operand1) {
                    .Stack => true,
                    else => false,
                };

                const to_is_stack = switch (binaryInstr.operand2) {
                    .Stack => true,
                    else => false,
                };

                switch (binaryInstr.operator) {
                    .ADD => {
                        if (from_is_stack and to_is_stack) {
                            try self.compiledPassedInstrs.append(self.allocator, .{
                                .Move = .{
                                    .from = binaryInstr.operand1,
                                    .to = .{ .Register = .R10 },
                                },
                            });
                            try self.compiledPassedInstrs.append(self.allocator, .{
                                .binaryInstr = .{
                                    .operator = .ADD,
                                    .operand1 = .{.Register = .R10},
                                    .operand2 = binaryInstr.operand2
                                }
                            });
                        }
                    },
                    .MULTIPLY => {
                        if (to_is_stack) {
                            try self.compiledPassedInstrs.append(self.allocator, .{
                                .Move = .{
                                    .from = binaryInstr.operand1,
                                    .to = .{ .Register = .R11 },
                                },
                            });
                            try self.compiledPassedInstrs.append(self.allocator, .{
                                .binaryInstr = .{
                                    .operator = .MULTIPLY,
                                    .operand1 = binaryInstr.operand1,
                                    .operand2 = .{ .Register = .R11 },
                                }
                            });
                            try self.compiledPassedInstrs.append(self.allocator, .{
                                .Move = .{
                                    .from = .{ .Register = .R11 },
                                    .to = binaryInstr.operand2
                                },
                            });
                        }
                    }
                }
            },
        }
    }
    
    pub fn fixInvalidMoveInstr(self: *AsmGeneration, instr: AsmInstruction) !void {
        switch (instr) {
            .Move => |moveInstr| {
                const from_is_stack = switch (moveInstr.from) {
                    .Stack => true,
                    else => false,
                };

                const to_is_stack = switch (moveInstr.to) {
                    .Stack => true,
                    else => false,
                };

                if (from_is_stack and to_is_stack) {
                    try self.compiledPassedInstrs.append(self.allocator, .{
                        .Move = .{
                            .from = moveInstr.from,
                            .to = .{ .Register = .R10 },
                        },
                    });

                    try self.compiledPassedInstrs.append(self.allocator, .{
                        .Move = .{
                            .from = .{ .Register = .R10 },
                            .to = moveInstr.to,
                        },
                    });
                } else {
                    try self.compiledPassedInstrs.append(self.allocator, instr);
                }
            },
            else => {
                try self.compiledPassedInstrs.append(self.allocator, instr);
            },
        }
    }

    pub fn fixPseudoRegisters(self: *AsmGeneration, instr: AsmInstruction) !AsmInstruction {
        return switch (instr) {
            .Move => |moveInstr| .{
                .Move = .{
                    .from = try self.fixOperandPseudo(moveInstr.from),
                    .to = try self.fixOperandPseudo(moveInstr.to),
                },
            },
            .Unary => |unaryInstr| .{
                .Unary = .{
                    .operator = unaryInstr.operator,
                    .operand = try self.fixOperandPseudo(unaryInstr.operand),
                },
            },
            else => instr,
        };
    }

    fn fixOperandPseudo(self: *AsmGeneration, operand: Operand) !Operand {
        return switch (operand) {
            .Pseudo => |pseudo| .{
                .Stack = try self.getOrCreateStackForIdentifier(pseudo.identifier),
            },
            else => operand,
        };
    }

    pub fn getIdentifier(self: *AsmGeneration, id: []const u8) ?StackSlot {
        return self.pseudoIdentifiersMap.get(id);
    }

    pub fn getOrCreateStackForIdentifier(self: *AsmGeneration, id: []const u8) !StackSlot {
        if (self.pseudoIdentifiersMap.get(id)) |slot| {
            return slot;
        }

        const s = StackSlot{
            .offset = self.pseudoIdRegistry.nextOffset(),
        };

        try self.pseudoIdentifiersMap.put(id, s);
        return s;
    }
};
