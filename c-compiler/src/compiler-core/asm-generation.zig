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
const TackyParam = tacky.TackyParam;
const TackyFunCall = tacky.TackyFunCall;
const TackyStaticVariable = tacky.TackyStaticVariable;

const sem = @import("./semantic-analysis.zig");
const SymbolTable = sem.SymbolTable;

pub const AsmProgram = struct {
    functions: []AsmTopLevel,
};

pub const AsmTopLevel = union(enum) { Function: AsmFunction, StaticVariable: AsmStaticVariable };

pub const AsmStaticVariable = struct { identifier: []const u8, global: bool = false, init: i64 };

pub const AsmFunction = struct {
    name: []const u8,
    global: bool,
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
    DeallocateStack: DeallocateStack,
    Push: Push,
    Call: Call,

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
    Data: DataRegister,

    pub fn toStr(self: *const Operand, buf: []u8) ![]const u8 {
        return switch (self.*) {
            .Register => |reg| reg.toStr(4),
            .Imm => |value| std.fmt.bufPrint(buf, "${d}", .{value}),
            .Pseudo => |pseudo| pseudo.toStr(),
            .Stack => |stack| stack.toStr(buf),
            .Data => |data| data.toStr(buf),
        };
    }
};

pub const DataRegister = struct {
    identifier: []const u8,

    pub fn toStr(self: DataRegister, buf: []u8) ![]const u8 {
        return std.fmt.bufPrint(
            buf,
            "_{s}(%rip)",
            .{self.identifier},
        );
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
                .DX => "%dl",
                .R10 => "%r10b",
                .R11 => "%r11b",
                .R9 => "%r9b",
                .R8 => "%r8b",
                .SI => "%sil",
                .DI => "%dil",
                .CX => "%cl",
            };
        }

        if (byteCount == 64) {
            return switch (self) {
                .AX => "%rax",
                .DX => "%rdx",
                .R10 => "%r10",
                .R11 => "%r11",
                .R9 => "%r9",
                .R8 => "%r8",
                .SI => "%si",
                .DI => "%rdi",
                .CX => "%rcx",
            };
        }

        return switch (self) {
            .AX => "%eax",
            .DX => "%edx",
            .R10 => "%r10d",
            .R11 => "%r11d",
            .R9 => "%r9d",
            .R8 => "%r8d",
            .SI => "%esi",
            .DI => "%edi",
            .CX => "%ecx",
        };
    }
};

pub const DeallocateStack = struct { bytes: i64 };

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
    symbols: *SymbolTable,

    instructions: std.ArrayList(AsmInstruction) = .empty,
    compiledPassedInstrs: std.ArrayList(AsmInstruction) = .empty,

    pseudoIdRegistry: PseudoRegistry = .{},
    pseudoIdentifiersMap: std.StringHashMap(StackSlot),

    tackyProgram: *const TackyProgram,
    programOutput: ?AsmProgram = null,

    pub fn init(
        allocator: std.mem.Allocator,
        tackyProgram: *const TackyProgram,
        symbols: *SymbolTable,
    ) AsmGeneration {
        return .{
            .allocator = allocator,
            .symbols = symbols,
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
            for (program.functions) |item| {
                switch (item) {
                    .Function => |fun| {
                        self.allocator.free(fun.instructions);
                    },
                    .StaticVariable => {},
                }
            }

            self.allocator.free(program.functions);
        }
    }

    pub fn build(self: *AsmGeneration) !void {
        if (self.programOutput != null) return error.AssemblyAlreadyBuilt;
        var functions: std.ArrayList(AsmTopLevel) = .empty;
        defer functions.deinit(self.allocator);
        errdefer for (functions.items) |item| {
            if (item == .Function) self.allocator.free(item.Function.instructions);
        };
        // Reserve before allocating instruction slices so appending cannot fail.
        try functions.ensureTotalCapacity(self.allocator, self.tackyProgram.functions.len);

        for (self.tackyProgram.functions) |tackyTopLevel| {
            switch (tackyTopLevel) {
                .Function => |fun| {
                    try functions.append(
                        self.allocator,
                        .{ .Function = try self.genFunction(fun) },
                    );
                },
                .StaticVariable => |staticVar| {
                    try functions.append(self.allocator, .{
                        .StaticVariable = try self.genStaticVariable(staticVar),
                    });
                },
            }
        }

        self.programOutput = .{ .functions = try functions.toOwnedSlice(self.allocator) };
    }

    pub fn genStaticVariable(self: *AsmGeneration, staticVar: TackyStaticVariable) !AsmStaticVariable {
        _ = self;
        return AsmStaticVariable{ .identifier = staticVar.identifier, .global = staticVar.global, .init = staticVar.init };
    }

    pub fn genFunction(
        self: *AsmGeneration,
        function: TackyFunction,
    ) !AsmFunction {
        self.instructions.clearRetainingCapacity();
        self.compiledPassedInstrs.clearRetainingCapacity();
        self.pseudoIdentifiersMap.clearRetainingCapacity();
        self.pseudoIdRegistry.resetOffset();

        try self.genParams(function.params);
        try self.genInstructions(function.body);
        try self.compilerPass();

        return .{
            .name = function.identifier,
            .global = function.global,
            .instructions = try self.compiledPassedInstrs.toOwnedSlice(
                self.allocator,
            ),
        };
    }

    pub fn genParams(self: *AsmGeneration, params: []TackyParam) !void {
        const argumentRegisters = [_]Register{
            .DI, .SI, .DX, .CX, .R8, .R9,
        };

        for (params, 0..) |param, index| {
            const source: Operand = if (index < 6)
                .{ .Register = argumentRegisters[index] }
            else
                .{
                    .Stack = .{
                        .offset = 16 +
                            @as(i64, @intCast(index - 6)) * 8,
                    },
                };

            try self.instructions.append(self.allocator, .{
                .Move = .{
                    .from = source,
                    .to = .{
                        .Pseudo = .{
                            .identifier = param.identifier,
                        },
                    },
                },
            });
        }
    }

    pub fn genInstructions(self: *AsmGeneration, tackyInstrs: []const TackyInstr) !void {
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
                .FunCall => |call| {
                    try self.genFunctionCall(call);
                },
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
        const argRegisters = [_]Register{
            .DI, .SI, .DX, .CX, .R8, .R9,
        };

        const regArgCount = @min(funCall.args.len, 6);
        const stackArgCount = if (funCall.args.len > 6) funCall.args.len - 6 else 0;

        const stackPadding: usize = if (@mod(stackArgCount, 2) != 0) 8 else 0;

        if (stackPadding != 0) {
            try self.instructions.append(self.allocator, .{
                .AllocateStack = .{ .bytes = @intCast(stackPadding) },
            });
        }

        // first 6 args -> registers
        for (funCall.args[0..regArgCount], 0..) |arg, i| {
            const asmArg = self.convertOperand(arg);

            try self.instructions.append(self.allocator, .{
                .Move = .{
                    .from = asmArg,
                    .to = .{ .Register = argRegisters[i] },
                },
            });
        }

        // remaining args -> stack, right-to-left
        var i: usize = funCall.args.len;
        while (i > regArgCount) {
            i -= 1;

            const asmArg = self.convertOperand(funCall.args[i]);

            switch (asmArg) {
                .Register, .Imm => {
                    try self.instructions.append(self.allocator, .{
                        .Push = .{ .operand = asmArg },
                    });
                },
                else => {
                    try self.instructions.append(self.allocator, .{
                        .Move = .{
                            .from = asmArg,
                            .to = .{ .Register = .AX },
                        },
                    });

                    try self.instructions.append(self.allocator, .{
                        .Push = .{ .operand = .{ .Register = .AX } },
                    });
                },
            }
        }

        try self.instructions.append(self.allocator, .{
            .Call = .{ .identifier = funCall.identifier },
        });

        const bytesToRemove: i64 = @intCast(
            8 * stackArgCount + stackPadding,
        );

        if (bytesToRemove != 0) {
            try self.instructions.append(self.allocator, .{
                .DeallocateStack = .{ .bytes = bytesToRemove },
            });
        }

        const asmDest = self.convertOperand(funCall.dst);

        try self.instructions.append(self.allocator, .{
            .Move = .{
                .from = .{ .Register = .AX },
                .to = asmDest,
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
        // FIXMe possible wrong round()
        try self.compiledPassedInstrs.insert(self.allocator, 0, .{
            .AllocateStack = .{
                .bytes = std.mem.alignForward(i64, self.pseudoIdRegistry.stackBytesNeeded(), 16),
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
                    .Stack, .Data => true,
                    else => false,
                };

                const op2_stack = switch (cmp.operand2) {
                    .Stack, .Data => true,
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
                    .Stack, .Data => true,
                    else => false,
                };

                const op2_stack = switch (b.operand2) {
                    .Stack, .Data => true,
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
                    .Stack, .Data => true,
                    else => false,
                };

                const to_stack = switch (m.to) {
                    .Stack, .Data => true,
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
                .Push = .{
                    .operand = try self.fixOperandPseudo(pushInstr.operand),
                },
            },
            else => instr,
        };
    }

    fn fixOperandPseudo(
        self: *AsmGeneration,
        operand: Operand,
    ) !Operand {
        return switch (operand) {
            .Pseudo => |pseudo| blk: {
                if (self.symbols.getSym(pseudo.identifier)) |symbol| {
                    switch (symbol.attr) {
                        .StaticAttr => {
                            break :blk .{
                                .Data = .{
                                    .identifier = pseudo.identifier,
                                },
                            };
                        },
                        .LocalAttr => {},
                        .FunAttr => {
                            return error.FunctionUsedAsVariable;
                        },
                    }
                }

                break :blk .{
                    .Stack = try self.getOrCreateStackForIdentifier(
                        pseudo.identifier,
                    ),
                };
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
