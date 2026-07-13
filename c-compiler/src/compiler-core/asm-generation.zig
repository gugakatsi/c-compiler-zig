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
const TackyCopy = tacky.TackyCopy;
const TackyJump = tacky.TackyJump;
const TackyJumpIfZero = tacky.TackyJumpIfZero;
const TackyJumpIfNotZero = tacky.TackyJumpIfNotZero;
const TackyLabel = tacky.TackyLabel;

pub const AsmProgram = struct {
    functions: []AsmFunction,
};

pub const AsmFunction = struct {
    name: []const u8,
    instructions: []AsmInstruction,
    stackSize: i32 = 0,
};

pub const AsmInstruction = union(enum) {
    Move: AsmMoveInstr,
    Unary: AsmUnary,
    Binary: AsmBinaryOpInstr,
    Jump: AsmJmpInstr,
    JumpCC: AsmJmpCC,
    JumpIfNotZero: AsmJmpCC,
    SetCC: AsmSetCCInstr,
    Set: AsmSetCCInstr,
    Cmp: AsmCmpInstr,
    Label: AsmLabelInstr,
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

pub const AsmCmpInstr = struct {
    operand1: Operand,
    operand2: Operand,
};

pub const AsmJmpInstr = struct {
    identifier: []const u8,
};

pub const AsmJmpCC = struct {
    condCode: AsmCondCode,
    identifier: []const u8,
};

pub const AsmSetCCInstr = struct {
    condCode: AsmCondCode,
    operand: Operand,
};

pub const AsmLabelInstr = struct {
    identifier: []const u8,
};

pub const AsmCondCode = enum { E, NE, G, GE, L, LE };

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
            .Register => |reg| reg.toStr(4),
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
    R9,
    R8,
    SI,
    DI,
    CX,

    pub fn toStr(self: Register, byteCount: usize) []const u8 {
        if (byteCount == 1) {
            return switch (self) {
                .AX => "%al",
                .R10 => "%r10b",
                .DX => "%dl",
                .R11 => "%r11b",
            };
        }

        return switch (self) {
            .AX => "%eax",
            .R10 => "%r10d",
            .DX => "%edx",
            .R11 => "%r11d",
        };
    }
};

pub const DeallocateStack = struct { bytes: i32 };

pub const Push = struct {
    operand: Operand,
};

pub const Call = struct {
    identifier: []const u8,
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
    programOutput: ?[]AsmFunction = null,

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
        const funcs: std.ArrayList(AsmFunction) = .empty;
        for (self.tackyProgram.functions) |func| {
            const asmFunc = try self.genFunction(func);
            try funcs.append(self.allocator, asmFunc);
        }
        return funcs.toOwnedSlice(self.allocator);
    }

    pub fn genFunction(self: *AsmGeneration, func: TackyFunction) !AsmFunction {
        const intrs: std.ArrayList(AsmInstruction) = .empty;
        const paramsInstrs = try self.genFuncParams(func.params, &instrs);
        const bodyInstrs = try self.genInstructions(func.body, &instrs);
        try self.compilerPass();
        return .{
            .name = func.identifier,
            .instructions = instrs.toOwnedSlice(self.allocator)
        };
    }

    pub fn genParams(self: *AsmGeneration, func: []TackyParam, instrs: *std.ArrayList(TackyInstr)) ![]TackyInstr {
        const registersArgs = try self.getRegArgs(func);
        const stackArgs = try self.getStackArgs(func);

        // Reg args
        for (registersArgs) |arg| {
            const reg = try self.getCurrentReg();
            try instrs.append(self.allocator, .{
                .Move = .{ .from = .{ .Register = .AX }, .to = .{ .Pseudo = .{ 
                    .identifier = arg.identifier
                }} },
            });
        }

        // Stack args
        for (stackArgs) |arg| {
            const stackNum = try self.getCurrentStack();
            try instrs.append(self.allocator, .{
                .Move = .{ .from = .{ .Stack = .{
                    .offset = stackNum
                } }, .to = .{ .Pseudo = .{ 
                    .identifier = arg.identifier
                }} },
            });
            try self.currentStackIncrease();
        }
    }

    pub fn genInstructions(self: *AsmGeneration, tackyInstrs: []const TackyInstr, instrs: *std.ArrayList(TackyInstr)) !void {
        for (tackyInstrs) |instr| {
            switch (instr) {
                .Return => |ret| try self.genReturn(ret),
                .Unary => |unary| try self.genUnary(unary),
                .BinaryOp => |binary| try self.genBinary(binary),
                .Copy => |copy| try self.genCopy(copy),
                .Jump => |jmp| try self.genJump(jmp),
                .JumpIfZero => |jmpIfZr| try self.genJumpIfZero(jmpIfZr),
                .JumpIfNotZero => |jmpIfNtZr| try self.genJumpIfNotZero(jmpIfNtZr),
                .Label => |label| try self.genLabel(label),
            }
        }
    }

    pub fn genCopy(self: *AsmGeneration, copy: TackyCopy) !void {
        try self.instructions.append(self.allocator, .{
            .Move = .{
                .from = self.convertOperand(copy.src),
                .to = self.convertOperand(copy.dst),
            },
        });
    }

    pub fn genJump(self: *AsmGeneration, jmp: TackyJump) !void {
        try self.instructions.append(self.allocator, .{
            .Jump = .{
                .identifier = jmp.target,
            },
        });
    }

    pub fn genJumpIfZero(self: *AsmGeneration, jmp: TackyJumpIfZero) !void {
        try self.instructions.append(self.allocator, .{
            .Cmp = .{
                .operand1 = .{ .Imm = 0 },
                .operand2 = self.convertOperand(jmp.condition),
            },
        });

        try self.instructions.append(self.allocator, .{
            .JumpCC = .{
                .condCode = .E,
                .identifier = jmp.target,
            },
        });
    }

    pub fn genJumpIfNotZero(self: *AsmGeneration, jmp: TackyJumpIfNotZero) !void {
        try self.instructions.append(self.allocator, .{
            .Cmp = .{
                .operand1 = .{ .Imm = 0 },
                .operand2 = self.convertOperand(jmp.condition),
            },
        });

        try self.instructions.append(self.allocator, .{
            .JumpCC = .{
                .condCode = .NE,
                .identifier = jmp.target,
            },
        });
    }

    pub fn genLabel(self: *AsmGeneration, label: TackyLabel) !void {
        try self.instructions.append(self.allocator, .{
            .Label = .{
                .identifier = label.identifier,
            },
        });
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
                try self.instructions.append(self.allocator, AsmInstruction.Cdq);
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
                try self.instructions.append(self.allocator, AsmInstruction.Cdq);
                try self.instructions.append(self.allocator, .{ .IDiv = .{
                    .operand = self.convertOperand(binary.src2),
                } });
                try self.instructions.append(self.allocator, .{
                    .Move = .{ .from = .{ .Register = .DX }, .to = self.convertOperand(binary.dst) },
                });
            },
            // Relational ops: == != > >= < <=
            .NOT_EQUAL, .EQUAL, .GREATER_THAN, .GREATER_OR_EQUAL, .LESS_THAN, .LESS_OR_EQUAL => {
                try self.instructions.append(self.allocator, .{
                    .Cmp = .{
                        // AT&T: cmpl rhs, lhs
                        .operand1 = self.convertOperand(binary.src2),
                        .operand2 = self.convertOperand(binary.src1),
                    },
                });

                try self.instructions.append(self.allocator, .{
                    .Move = .{
                        .from = .{ .Imm = 0 },
                        .to = self.convertOperand(binary.dst),
                    },
                });

                try self.instructions.append(self.allocator, .{
                    .SetCC = .{
                        .condCode = try self.convertRelationOperator(binary.operator),
                        .operand = self.convertOperand(binary.dst),
                    },
                });
            },
            //  // ADD, SUBSTRACT, MULTIPLY
            else => {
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
        if (unary.operator == TackyUnaryOperator.NOT) {
            try self.instructions.append(self.allocator, .{
                .Cmp = .{
                    .operand1 = .{ .Imm = 0 },
                    .operand2 = self.convertOperand(unary.src),
                },
            });

            try self.instructions.append(self.allocator, .{
                .Move = .{
                    .from = .{ .Imm = 0 },
                    .to = self.convertOperand(unary.dst),
                },
            });

            try self.instructions.append(self.allocator, .{
                .SetCC = .{
                    .condCode = .E,
                    .operand = self.convertOperand(unary.dst),
                },
            });
            return;
        }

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

    pub fn genFunctionCall(self: *AsmGeneration, funCall: TackyFunCall) !void {
        // arg regs = DI, SI, DX, CX, R8, R9
        // adjust stack alignment
        var stackPadding = 0;
        if (@mod((funCall.args.length), 2) != 0) {
            stackPadding = 8;
        }

        const regArgs = []; // 1st 6
        const stackArgs = []; // rmng

        if (stackPadding != 0) {
            // AllocateStack
            try self.instructions.append(self.allocator, .{
                .AllocateStack = .{
                    .bytes = stackPadding
                }
            });
        }

        // pass args in registers
        var regIndex = 0;
        for (argRegisters) |tackyArg| {
            const assmblyArg = try self.convertOperand(tackyArg);
            try self.instructions.append(self.allocator, .{
                .Move = .{
                    .from = assmblyArg,
                    .to = .{
                        .Register = .AX
                    }
                },
            });
            // increase regIndex , need helper
        }

        // pass args on stack reverse()
        for (stackArgs) |stackArgs| {
            const assemblyArg = try self.convertOperand(stackArgs);
            switch(assemblyArg) {
                .Register, .Imm => {
                    try self.instructions.append(self.allocator, .{
                        .Push = .{
                            .operand = assemblyArg
                        }
                    });
                },
                else => {
                    try self.instructions.append(self.allocator, .{
                        .Move = .{
                            .from = assemblyArg,
                            .to = .{
                                .Register = .AX
                            }
                        },
                    });
                    try self.instructions.append(self.allocator, .{
                        .Push = .{
                            .operand = .{
                                .Register = .AX
                            }
                        }
                    });
                }
            }
        }

        // emit call instrs
        try self.instructions.append(self.allocator, .{
            .Call = .{
                .identifier = funCall.identifier
            }
        });

        // adjust stack pointer
        const bytesToRemove = 8 * stackArgs.length + stackPadding;
        if (bytesToRemove != 0) {
            try self.instructions.append(self.allocator, .{
                .DeallocateStack = .{
                    .bytes = bytesToRemove
                }
            });
        }

        // retrieve return value
        const assemblyDst = try self.convertOperand(funCall.dst);
        try self.instructions.append(self.allocator, .{
            .Move = .{
                .from = assemblyDst,
                .to = .{
                    .Register = .AX
                }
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
            else => {
                return AsmBinaryOperator.REMAINDER;
            },
        };
    }

    pub fn convertUnaryOperator(self: *AsmGeneration, unaryOperator: TackyUnaryOperator) AsmUnaryOperator {
        _ = self;
        return switch (unaryOperator) {
            .NOT => .NOT,
            .NEGATE => .NEG,
            .COMPLEMENT => .NOT,
        };
    }

    pub fn convertRelationOperator(self: *AsmGeneration, operator: TackyBinaryOperator) !AsmCondCode {
        _ = self;
        switch (operator) {
            .EQUAL => {
                return AsmCondCode.E;
            },
            .NOT_EQUAL => {
                return AsmCondCode.NE;
            },
            .LESS_THAN => {
                return AsmCondCode.L;
            },
            .LESS_OR_EQUAL => {
                return AsmCondCode.LE;
            },
            .GREATER_THAN => {
                return AsmCondCode.G;
            },
            .GREATER_OR_EQUAL => {
                return AsmCondCode.GE;
            },
            else => {
                return error.AsmGenErrorNoSuchRelationOperatorConversionToAsmCondCode;
            },
        }
    }

    pub fn compilerPass(self: *AsmGeneration) !void {
        self.compiledPassedInstrs.clearRetainingCapacity();

        var pass1 = std.ArrayList(AsmInstruction).empty;
        defer pass1.deinit(self.allocator);

        var pass2 = std.ArrayList(AsmInstruction).empty;
        defer pass2.deinit(self.allocator);

        // Pass 1: pseudo -> stack
        for (self.instructions.items) |instr| {
            try pass1.append(self.allocator, try self.fixPseudoRegisters(instr));
        }

        // Pass 2: illegal mov mem->mem
        for (pass1.items) |instr| {
            try self.fixInvalidMoveInstrInto(instr, &pass2);
        }

        // Pass 3: illegal binary/idiv forms
        for (pass2.items) |instr| {
            try self.fixBinaryOpInstrInto(instr, &self.compiledPassedInstrs);
        }

        // Insert stack alloc at front after pseudo pass knows stack size.
        try self.compiledPassedInstrs.insert(self.allocator, 0, .{
            .AllocateStack = .{
                .bytes = self.pseudoIdRegistry.stackBytesNeeded(),
            },
        });
    }

    pub fn fixBinaryOpInstrInto(
        self: *AsmGeneration,
        instr: AsmInstruction,
        out: *std.ArrayList(AsmInstruction),
    ) !void {
        switch (instr) {
            .IDiv => |idiv| {
                switch (idiv.operand) {
                    .Imm => {
                        try out.append(self.allocator, .{
                            .Move = .{
                                .from = idiv.operand,
                                .to = .{ .Register = .R10 },
                            },
                        });

                        try out.append(self.allocator, .{
                            .IDiv = .{
                                .operand = .{ .Register = .R10 },
                            },
                        });
                    },
                    else => try out.append(self.allocator, instr),
                }
            },

            .Cmp => |cmp| {
                const op1_stack = switch (cmp.operand1) {
                    .Stack => true,
                    else => false,
                };

                const op2_stack = switch (cmp.operand2) {
                    .Stack => true,
                    else => false,
                };

                const op2_constant = switch (cmp.operand2) {
                    .Imm => true,
                    else => false,
                };

                if (op1_stack and op2_stack) {
                    try out.append(self.allocator, .{
                        .Move = .{
                            .from = cmp.operand1,
                            .to = .{ .Register = .R10 },
                        },
                    });
                    try out.append(self.allocator, .{
                        .Cmp = .{
                            .operand1 = .{ .Register = .R10 },
                            .operand2 = cmp.operand2,
                        },
                    });
                    return;
                } else if (op2_constant) {
                    try out.append(self.allocator, .{
                        .Move = .{
                            .from = cmp.operand2,
                            .to = .{ .Register = .R11 },
                        },
                    });
                    try out.append(self.allocator, .{
                        .Cmp = .{
                            .operand1 = cmp.operand1,
                            .operand2 = .{ .Register = .R11 },
                        },
                    });
                    return;
                }

                try out.append(self.allocator, instr);
            },

            .Binary => |b| {
                const op1_stack = switch (b.operand1) {
                    .Stack => true,
                    else => false,
                };

                const op2_stack = switch (b.operand2) {
                    .Stack => true,
                    else => false,
                };

                // addl/subl cannot be mem -> mem
                if ((b.operator == .ADD or b.operator == .SUBSTRACT) and op1_stack and op2_stack) {
                    try out.append(self.allocator, .{
                        .Move = .{
                            .from = b.operand1,
                            .to = .{ .Register = .R10 },
                        },
                    });

                    try out.append(self.allocator, .{
                        .Binary = .{
                            .operator = b.operator,
                            .operand1 = .{ .Register = .R10 },
                            .operand2 = b.operand2,
                        },
                    });

                    return;
                }

                // imull src, dst usually needs dst register if dst is memory in your design.
                if (b.operator == .MULTIPLY and op2_stack) {
                    try out.append(self.allocator, .{
                        .Move = .{
                            .from = b.operand2,
                            .to = .{ .Register = .R11 },
                        },
                    });

                    try out.append(self.allocator, .{
                        .Binary = .{
                            .operator = .MULTIPLY,
                            .operand1 = b.operand1,
                            .operand2 = .{ .Register = .R11 },
                        },
                    });

                    try out.append(self.allocator, .{
                        .Move = .{
                            .from = .{ .Register = .R11 },
                            .to = b.operand2,
                        },
                    });

                    return;
                }

                try out.append(self.allocator, instr);
            },

            else => try out.append(self.allocator, instr),
        }
    }

    pub fn fixInvalidMoveInstrInto(
        self: *AsmGeneration,
        instr: AsmInstruction,
        out: *std.ArrayList(AsmInstruction),
    ) !void {
        switch (instr) {
            .Move => |m| {
                const from_stack = switch (m.from) {
                    .Stack => true,
                    else => false,
                };

                const to_stack = switch (m.to) {
                    .Stack => true,
                    else => false,
                };

                if (from_stack and to_stack) {
                    try out.append(self.allocator, .{
                        .Move = .{
                            .from = m.from,
                            .to = .{ .Register = .R10 },
                        },
                    });

                    try out.append(self.allocator, .{
                        .Move = .{
                            .from = .{ .Register = .R10 },
                            .to = m.to,
                        },
                    });
                } else {
                    try out.append(self.allocator, instr);
                }
            },
            else => try out.append(self.allocator, instr),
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
            .Binary => |b| .{
                .Binary = .{
                    .operator = b.operator,
                    .operand1 = try self.fixOperandPseudo(b.operand1),
                    .operand2 = try self.fixOperandPseudo(b.operand2),
                },
            },
            .Cmp => |c| .{
                .Cmp = .{
                    .operand1 = try self.fixOperandPseudo(c.operand1),
                    .operand2 = try self.fixOperandPseudo(c.operand2),
                },
            },
            .SetCC => |s| .{
                .SetCC = .{
                    .condCode = s.condCode,
                    .operand = try self.fixOperandPseudo(s.operand),
                },
            },
            .IDiv => |idivInstr| .{
                .IDiv = .{
                    .operand = try self.fixOperandPseudo(idivInstr.operand),
                },
            },
            .Push => |pushInstr| .{
                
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
