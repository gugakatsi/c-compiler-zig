const std = @import("std");
const trees = @import("./ast.zig");

const Tree = trees.Tree;
const Statement = trees.Statement;
const ReturnStatement = trees.ReturnStatement;
const Expr = trees.Expr;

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

        // macOS x86_64 style
        try w.print(".globl _{s}\n", .{fun.name});
        try w.print("_{s}:\n", .{fun.name});

        for (fun.instructions) |instr| {
            try self.writeInstr(instr);
        }
    }

    pub fn writeInstr(self: *CodeEmission, instr: AsmInstruction) !void {
        switch (instr) {
            .Move => |mov| try self.writeMovInstr(mov),
            .Ret => |ret| try self.writeRetInstr(ret),
        }
    }

    pub fn writeMovInstr(self: *CodeEmission, mov: asmGen.AsmMoveInstr) !void {
        const w = self.asmCode.writer(self.allocator);

        var buf: [64]u8 = undefined;
        const line = try mov.toStr(&buf);

        try w.print("    {s}\n", .{line});
    }

    pub fn writeRetInstr(self: *CodeEmission, ret: asmGen.ReturnInstr) !void {
        _ = ret;
        const w = self.asmCode.writer(self.allocator);
        try w.writeAll("    ret\n");
    }
};
