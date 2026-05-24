const std = @import("std");

const asmGen = @import("./asm-generation.zig");
const AsmProgram = asmGen.AsmProgram;
const AsmFunction = asmGen.AsmFunction;
const AsmInstruction = asmGen.AsmInstruction;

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
        try self.writeProgram(self.program);
    }

    pub fn toStr(self: *CodeEmission) []const u8 {
        return self.asmCode.items;
    }

    pub fn writeProgram(self: *CodeEmission, program: AsmProgram) !void {
        try self.writeFunction(program.function);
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
            .Move => |mov| try self.writeMovInstr(mov),
            .Unary => |unary| try self.writeUnaryInstr(unary),
            .BinaryOp => |binary| try self.writeBinaryInstr(binary),
            .IDiv => |Idiv| try self.writeIDivInstr(Idiv),
            .Cdq => try self.writeCdqInstr(),
            .AllocateStack => |allocStack| try self.writeAllocStack(allocStack),
            .Ret => |ret| try self.writeRetInstr(ret),
        }
    }

    pub fn writeMovInstr(self: *CodeEmission, mov: asmGen.AsmMoveInstr) !void {
        const w = self.asmCode.writer(self.allocator);

        var buf: [64]u8 = undefined;
        const line = try mov.toStr(&buf);

        try w.print("    {s}\n", .{line});
    }

    pub fn writeIDivInstr(self: *CodeEmission, idiv: asmGen.IDiv) !void {
        const w = self.asmCode.writer(self.allocator);

        const operand = self.convertOperand(idiv.operand);
        var buf: [64]u8 = undefined;
        const operand1_str = try operand.toStr(&buf);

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

        try w.print("    {s} {s} {s}\n", .{ self.convertBinaryOperator(binary.operator), operand1_str, operand2_str });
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
};
