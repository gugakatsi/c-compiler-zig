const std = @import("std");

const asmGen = @import("./asm-generation.zig");
const AsmProgram = asmGen.AsmProgram;
const AsmFunction = asmGen.AsmFunction;
const AsmInstruction = asmGen.AsmInstruction;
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
        for (self.program.functions) |asmFunc| {
            try self.writeFunction(asmFunc);
        }
    }

    pub fn toStr(self: *CodeEmission) []const u8 {
        return self.asmCode.items;
    }

    pub fn writeFunction(self: *CodeEmission, fun: AsmFunction) !void {
        const w = self.asmCode.writer(self.allocator);

        try w.print(".globl _{s}\n", .{fun.name});
        try w.print("_{s}:\n", .{fun.name});
        try w.writeAll("    pushq %rbp\n");
        try w.writeAll("    movq %rsp, %rbp\n");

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

    pub fn writeStaticVariable(self: *CodeEmission, instr: AsmStaticVariable) !void {
        const w = self.asmCode.writer(self.allocator);
        switch (instr.init) |_| {
            0 => {
                if (instr.global) {
                    try self.writeGlobalDirective(instr.identifier);
                }
                try w.print("  .bss\n", .{identifier});
                try self.writeAligmentDirective();
                try w.print("{s}\n", .{identifier});
                try w.print("  .zero 4\n", .{});
            },
            else => {
                if (instr.global) {
                    try self.writeGlobalDirective(instr.identifier);
                }
                try w.print("  .data\n", .{identifier});
                try self.writeAligmentDirective();
                try w.print("{s}\n", .{identifier});
                try w.print("  .long {d}\n", .{instr.init});
            },
        }
    }

    pub fn writeGlobalDirective(self: *CodeEmission, identifier: []const u8) !void {
        const w = self.asmCode.writer(self.allocator);
        try w.print(".globl <{s}>\n", .{identifier});
    }

    pub fn writeAligmentDirective(self: *CodeEmission) !void {
        const w = self.asmCode.writer(self.allocator);
        try w.print(".balign <{d}>\n", .{4}); // MACOS ONLY Balign
    }

    pub fn writeDeallocateStackInstr(self: *CodeEmission, instr: DeallocateStack) !void {
        const w = self.asmCode.writer(self.allocator);
        try w.print("addq ${d}, %rsp\n", .{instr.bytes});
    }

    pub fn writePushInstr(
        self: *CodeEmission,
        instr: asmGen.Push,
    ) !void {
        const w = self.asmCode.writer(self.allocator);

        var buf: [64]u8 = undefined;

        const operandString = switch (instr.operand) {
            .Register => |register| register.toStr(64),
            else => try instr.operand.toStr(&buf),
        };

        try w.print(
            "    pushq {s}\n",
            .{operandString},
        );
    }

    pub fn writeCallInstr(
        self: *CodeEmission,
        instr: asmGen.Call,
    ) !void {
        const w = self.asmCode.writer(self.allocator);

        try w.print(
            "    call _{s}\n",
            .{instr.identifier},
        );
    }

    pub fn writeLabelInstr(self: *CodeEmission, instr: asmGen.AsmLabelInstr) !void {
        const w = self.asmCode.writer(self.allocator);
        try w.print(".L{s}:\n", .{instr.identifier});
    }

    pub fn writeJumpInstr(self: *CodeEmission, instr: asmGen.AsmJmpInstr) !void {
        const w = self.asmCode.writer(self.allocator);
        try w.print("    jmp .L{s}\n", .{instr.identifier});
    }

    pub fn writeJumpCCInstr(self: *CodeEmission, instr: asmGen.AsmJmpCC) !void {
        const w = self.asmCode.writer(self.allocator);
        try w.print("    j{s} .L{s}\n", .{ self.convertAsmCondCode(instr.condCode), instr.identifier });
    }

    pub fn writeSetCCInstr(self: *CodeEmission, instr: asmGen.AsmSetCCInstr) !void {
        const w = self.asmCode.writer(self.allocator);

        var buf: [64]u8 = undefined;
        const operand1_str = switch (instr.operand) {
            .Register => |register| register.toStr(1),
            else => try instr.operand.toStr(&buf),
        };

        try w.print("    set{s} {s}\n", .{ self.convertAsmCondCode(instr.condCode), operand1_str });
    }

    pub fn writeCmpInstr(self: *CodeEmission, instr: asmGen.AsmCmpInstr) !void {
        const w = self.asmCode.writer(self.allocator);

        var buf1: [64]u8 = undefined;
        var buf2: [64]u8 = undefined;

        const operand1_str = try instr.operand1.toStr(&buf1);
        const operand2_str = try instr.operand2.toStr(&buf2);

        try w.print("    cmpl {s}, {s}\n", .{ operand1_str, operand2_str });
    }

    pub fn writeMovInstr(self: *CodeEmission, mov: asmGen.AsmMoveInstr) !void {
        const w = self.asmCode.writer(self.allocator);

        var buf: [64]u8 = undefined;
        const line = try mov.toStr(&buf);

        try w.print("    {s}\n", .{line});
    }

    pub fn writeIDivInstr(self: *CodeEmission, idiv: asmGen.AsmIDivInstr) !void {
        const w = self.asmCode.writer(self.allocator);

        var buf: [64]u8 = undefined;
        const operand1_str = try idiv.operand.toStr(&buf);

        try w.print("    idivl {s}\n", .{operand1_str});
    }

    pub fn writeCdqInstr(self: *CodeEmission) !void {
        const w = self.asmCode.writer(self.allocator);
        try w.print("    cdq\n", .{});
    }

    pub fn writeBinaryInstr(self: *CodeEmission, binary: asmGen.AsmBinaryOpInstr) !void {
        const w = self.asmCode.writer(self.allocator);

        var buf: [64]u8 = undefined;
        const operand1_str = try binary.operand1.toStr(&buf);
        var buf1: [64]u8 = undefined;
        const operand2_str = try binary.operand2.toStr(&buf1);

        try w.print("    {s} {s}, {s}\n", .{ try self.convertBinaryOperator(binary.operator), operand1_str, operand2_str });
    }

    pub fn writeUnaryInstr(self: *CodeEmission, unary: asmGen.AsmUnary) !void {
        const w = self.asmCode.writer(self.allocator);

        var buf: [64]u8 = undefined;
        const operand_str = try unary.operand.toStr(&buf);

        try w.print("    {s} {s}\n", .{
            self.convertUnaryOperator(unary.operator),
            operand_str,
        });
    }

    pub fn writeAllocStack(self: *CodeEmission, stack: asmGen.AllocateStack) !void {
        const w = self.asmCode.writer(self.allocator);
        try w.print("    subq ${d}, %rsp\n", .{stack.bytes});
    }

    pub fn writeRetInstr(self: *CodeEmission, ret: asmGen.ReturnInstr) !void {
        _ = ret;
        const w = self.asmCode.writer(self.allocator);
        try w.writeAll("    movq %rbp, %rsp\n");
        try w.writeAll("    popq %rbp\n");
        try w.writeAll("    ret\n");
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
