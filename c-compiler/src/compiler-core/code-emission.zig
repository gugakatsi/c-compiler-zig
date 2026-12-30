const std = @import("std");

const asmGen = @import("./asm-generation.zig");
const AsmProgram = asmGen.AsmProgram;
const AsmFunction = asmGen.AsmFunction;
const AsmInstruction = asmGen.AsmInstruction;
const AsmStaticVariable = asmGen.AsmStaticVariable;
const DeallocateStack = asmGen.DeallocateStack;
const Push = asmGen.Push;
const Call = asmGen.Call;

// x64 arch code-emission
pub const CodeEmission = struct {
    allocator: std.mem.Allocator,
    program: AsmProgram,
    asmCode: std.ArrayList(u8),

    pub fn init(allocator: std.mem.Allocator, program: AsmProgram) CodeEmission {
        return .{
            .allocator = allocator,
            .program = program,
            .asmCode = .empty,
        };
    }

    pub fn deinit(self: *CodeEmission) void {
        self.asmCode.deinit(self.allocator);
    }

    pub fn buildCode(self: *CodeEmission) !void {
        for (self.program.functions) |item| {
            switch (item) {
                .Function => |fun| {
                    try self.writeFunction(fun);
                },
                .StaticVariable => |variable| {
                    try self.writeStaticVariable(variable);
                },
            }
        }
    }

    pub fn toStr(self: *CodeEmission) []const u8 {
        return self.asmCode.items;
    }

    pub fn writeFunction(
        self: *CodeEmission,
        fun: AsmFunction,
    ) !void {
        if (fun.global) {
            try self.writeGlobalDirective(fun.name);
        }

        try self.asmCode.appendSlice(self.allocator, "    .text\n");
        try self.asmCode.print(self.allocator, "_{s}:\n", .{fun.name});
        try self.asmCode.appendSlice(self.allocator, "    pushq %rbp\n");
        try self.asmCode.appendSlice(self.allocator, "    movq %rsp, %rbp\n");

        for (fun.instructions) |instr| {
            try self.writeInstr(instr);
        }
    }

    pub fn writeInstr(self: *CodeEmission, instr: AsmInstruction) !void {
        switch (instr) {
            .DeallocateStack => |deallocStack| {
                try self.writeDeallocateStackInstr(deallocStack);
            },
            .Push => |push| {
                try self.writePushInstr(push);
            },
            .Call => |call| {
                try self.writeCallInstr(call);
            },
            .Move => |mov| try self.writeMovInstr(mov),
            .Unary => |unary| try self.writeUnaryInstr(unary),
            .Binary => |binary| try self.writeBinaryInstr(binary),
            .Jump => |jump| try self.writeJumpInstr(jump),
            .JumpCC => |jumpCC| try self.writeJumpCCInstr(jumpCC),
            .SetCC => |setCC| try self.writeSetCCInstr(setCC),
            .Cmp => |cmp| try self.writeCmpInstr(cmp),
            .Label => |label| try self.writeLabelInstr(label),
            .IDiv => |Idiv| try self.writeIDivInstr(Idiv),
            .Cdq => try self.writeCdqInstr(),
            .AllocateStack => |allocStack| try self.writeAllocStack(allocStack),
            .Ret => |ret| try self.writeRetInstr(ret),
            else => {
                return error.CodeEmissionErrorNoSuchInstrSupport;
            },
        }
    }

    pub fn writeStaticVariable(
        self: *CodeEmission,
        instr: AsmStaticVariable,
    ) !void {
        if (instr.global) {
            try self.writeGlobalDirective(instr.identifier);
        }

        if (instr.init == 0) {
            try self.asmCode.appendSlice(self.allocator, "    .bss\n");
        } else {
            try self.asmCode.appendSlice(self.allocator, "    .data\n");
        }

        try self.writeAlignmentDirective();
        try self.asmCode.print(self.allocator, "_{s}:\n", .{instr.identifier});

        if (instr.init == 0) {
            try self.asmCode.appendSlice(self.allocator, "    .zero 4\n");
        } else {
            try self.asmCode.print(self.allocator, "    .long {d}\n", .{instr.init});
        }
    }

    pub fn writeGlobalDirective(
        self: *CodeEmission,
        identifier: []const u8,
    ) !void {
        try self.asmCode.print(self.allocator, ".globl _{s}\n", .{identifier});
    }

    pub fn writeAlignmentDirective(
        self: *CodeEmission,
    ) !void {
        try self.asmCode.appendSlice(self.allocator, "    .balign 4\n");
    }

    pub fn writeDeallocateStackInstr(self: *CodeEmission, instr: DeallocateStack) !void {
        try self.asmCode.print(self.allocator, "addq ${d}, %rsp\n", .{instr.bytes});
    }

    pub fn writePushInstr(
        self: *CodeEmission,
        instr: asmGen.Push,
    ) !void {
        var buf: [64]u8 = undefined;

        const operandString = switch (instr.operand) {
            .Register => |register| register.toStr(64),
            else => try instr.operand.toStr(&buf),
        };

        try self.asmCode.print(
            self.allocator,
            "    pushq {s}\n",
            .{operandString},
        );
    }

    pub fn writeCallInstr(
        self: *CodeEmission,
        instr: asmGen.Call,
    ) !void {
        try self.asmCode.print(
            self.allocator,
            "    call _{s}\n",
            .{instr.identifier},
        );
    }

    pub fn writeLabelInstr(self: *CodeEmission, instr: asmGen.AsmLabelInstr) !void {
        try self.asmCode.print(self.allocator, ".L{s}:\n", .{instr.identifier});
    }

    pub fn writeJumpInstr(self: *CodeEmission, instr: asmGen.AsmJmpInstr) !void {
        try self.asmCode.print(self.allocator, "    jmp .L{s}\n", .{instr.identifier});
    }

    pub fn writeJumpCCInstr(self: *CodeEmission, instr: asmGen.AsmJmpCC) !void {
        try self.asmCode.print(self.allocator, "    j{s} .L{s}\n", .{ self.convertAsmCondCode(instr.condCode), instr.identifier });
    }

    pub fn writeSetCCInstr(self: *CodeEmission, instr: asmGen.AsmSetCCInstr) !void {
        var buf: [64]u8 = undefined;
        const operand1_str = switch (instr.operand) {
            .Register => |register| register.toStr(1),
            else => try instr.operand.toStr(&buf),
        };

        try self.asmCode.print(self.allocator, "    set{s} {s}\n", .{ self.convertAsmCondCode(instr.condCode), operand1_str });
    }

    pub fn writeCmpInstr(self: *CodeEmission, instr: asmGen.AsmCmpInstr) !void {
        var buf1: [64]u8 = undefined;
        var buf2: [64]u8 = undefined;

        const operand1_str = try instr.operand1.toStr(&buf1);
        const operand2_str = try instr.operand2.toStr(&buf2);

        try self.asmCode.print(self.allocator, "    cmpl {s}, {s}\n", .{ operand1_str, operand2_str });
    }

    pub fn writeMovInstr(self: *CodeEmission, mov: asmGen.AsmMoveInstr) !void {
        var buf: [64]u8 = undefined;
        const line = try mov.toStr(&buf);

        try self.asmCode.print(self.allocator, "    {s}\n", .{line});
    }

    pub fn writeIDivInstr(self: *CodeEmission, idiv: asmGen.AsmIDivInstr) !void {
        var buf: [64]u8 = undefined;
        const operand1_str = try idiv.operand.toStr(&buf);

        try self.asmCode.print(self.allocator, "    idivl {s}\n", .{operand1_str});
    }

    pub fn writeCdqInstr(self: *CodeEmission) !void {
        try self.asmCode.print(self.allocator, "    cdq\n", .{});
    }

    pub fn writeBinaryInstr(self: *CodeEmission, binary: asmGen.AsmBinaryOpInstr) !void {
        var buf: [64]u8 = undefined;
        const operand1_str = try binary.operand1.toStr(&buf);
        var buf1: [64]u8 = undefined;
        const operand2_str = try binary.operand2.toStr(&buf1);

        try self.asmCode.print(self.allocator, "    {s} {s}, {s}\n", .{ try self.convertBinaryOperator(binary.operator), operand1_str, operand2_str });
    }

    pub fn writeUnaryInstr(self: *CodeEmission, unary: asmGen.AsmUnary) !void {
        var buf: [64]u8 = undefined;
        const operand_str = try unary.operand.toStr(&buf);

        try self.asmCode.print(self.allocator, "    {s} {s}\n", .{
            self.convertUnaryOperator(unary.operator),
            operand_str,
        });
    }

    pub fn writeAllocStack(self: *CodeEmission, stack: asmGen.AllocateStack) !void {
        try self.asmCode.print(self.allocator, "    subq ${d}, %rsp\n", .{stack.bytes});
    }

    pub fn writeRetInstr(self: *CodeEmission, ret: asmGen.ReturnInstr) !void {
        _ = ret;
        try self.asmCode.appendSlice(self.allocator, "    movq %rbp, %rsp\n");
        try self.asmCode.appendSlice(self.allocator, "    popq %rbp\n");
        try self.asmCode.appendSlice(self.allocator, "    ret\n");
    }

    pub fn convertBinaryOperator(self: *CodeEmission, operator: asmGen.AsmBinaryOperator) ![]const u8 {
        _ = self;
        return switch (operator) {
            .ADD => "addl",
            .SUBSTRACT => "subl",
            .MULTIPLY => "imull",
            else => {
                return error.CodeEmissionErrorNoStrForSuchBinaryOperatorProbablyIdiv;
            },
        };
    }

    pub fn convertUnaryOperator(self: *CodeEmission, operator: asmGen.AsmUnaryOperator) []const u8 {
        _ = self;
        return switch (operator) {
            .NOT => "notl",
            .NEG => "negl",
        };
    }

    pub fn convertAsmCondCode(self: *CodeEmission, code: asmGen.AsmCondCode) []const u8 {
        _ = self;
        return switch (code) {
            .E => {
                return "e";
            },
            .NE => {
                return "ne";
            },
            .L => {
                return "l";
            },
            .LE => {
                return "le";
            },
            .G => {
                return "g";
            },
            .GE => {
                return "ge";
            },
        };
    }
};
