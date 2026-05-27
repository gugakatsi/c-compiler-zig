const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");
const asm_mod = CompilerCore.asmGeneration;
const tacky_mod = CompilerCore.tacky;

const AsmProgram = asm_mod.AsmProgram;
const AsmFunction = asm_mod.AsmFunction;
const AsmInstruction = asm_mod.AsmInstruction;
const AsmMoveInstr = asm_mod.AsmMoveInstr;
const AsmUnary = asm_mod.AsmUnary;
const AllocateStack = asm_mod.AllocateStack;
const ReturnInstr = asm_mod.ReturnInstr;
const Operand = asm_mod.Operand;
const Register = asm_mod.Register;
const StackSlot = asm_mod.StackSlot;
const PseudoRegister = asm_mod.PseudoRegister;
const AsmUnaryOperator = asm_mod.AsmUnaryOperator;
const AsmGeneration = asm_mod.AsmGeneration;

const TackyProgram = tacky_mod.TackyProgram;
const TackyFunction = tacky_mod.TackyFunction;
const TackyInstr = tacky_mod.TackyInstr;
const TackyVal = tacky_mod.TackyVal;
const TackyReturn = tacky_mod.TackyReturn;
const TackyUnaryOp = tacky_mod.TackyUnaryOp;
const TackyUnaryOperator = tacky_mod.TackyUnaryOperator;
const TackyTempVar = tacky_mod.TackyTempVar;

fn makeReturnProgram(allocator: std.mem.Allocator, name: []const u8, value: i64) !TackyProgram {
    const body = try allocator.alloc(TackyInstr, 1);
    body[0] = .{
        .Return = .{
            .val = .{ .Constant = value },
        },
    };

    return .{
        .function = .{
            .identifier = name,
            .body = body,
        },
    };
}

fn makeUnaryProgram(
    allocator: std.mem.Allocator,
    name: []const u8,
    op: TackyUnaryOperator,
    src_value: i64,
    tmp_name: []const u8,
) !TackyProgram {
    const body = try allocator.alloc(TackyInstr, 2);

    body[0] = .{
        .Unary = .{
            .operator = op,
            .src = .{ .Constant = src_value },
            .dst = .{ .Var = .{ .name = tmp_name } },
        },
    };

    body[1] = .{
        .Return = .{
            .val = .{ .Var = .{ .name = tmp_name } },
        },
    };

    return .{
        .function = .{
            .identifier = name,
            .body = body,
        },
    };
}

fn freeTackyProgram(allocator: std.mem.Allocator, prog: *TackyProgram) void {
    allocator.free(prog.function.body);
}

test "Register toStr" {
    try testing.expectEqualStrings("%eax", Register.AX.toStr(4));
    try testing.expectEqualStrings("%r10d", Register.R10.toStr(4));
}

test "Operand immediate toStr" {
    var buf: [32]u8 = undefined;
    const op = Operand{ .Imm = 123 };

    const s = try op.toStr(&buf);
    try testing.expectEqualStrings("$123", s);
}

test "Operand stack toStr" {
    var buf: [32]u8 = undefined;
    const op = Operand{ .Stack = .{ .offset = -4 } };

    const s = try op.toStr(&buf);
    try testing.expectEqualStrings("-4(%rbp)", s);
}

test "AsmMoveInstr toStr" {
    var buf: [64]u8 = undefined;
    const mov = AsmMoveInstr{
        .from = .{ .Imm = 7 },
        .to = .{ .Register = .AX },
    };

    const s = try mov.toStr(&buf);
    try testing.expectEqualStrings("movl $7, %eax", s);
}

test "AsmUnary toStr negate" {
    var buf: [64]u8 = undefined;
    const u = AsmUnary{
        .operator = .NEG,
        .operand = .{ .Register = .AX },
    };

    const s = try u.toStr(&buf);
    try testing.expectEqualStrings("negl %eax", s);
}

test "AllocateStack toStr" {
    var buf: [64]u8 = undefined;
    const a = AllocateStack{ .bytes = 16 };

    const s = try a.toStr(&buf);
    try testing.expectEqualStrings("subq $16, %rsp", s);
}

test "ReturnInstr toStr" {
    const r = ReturnInstr{};
    try testing.expectEqualStrings("ret", r.toStr());
}

test "convertUnaryOperator maps negate and complement" {
    var prog = try makeReturnProgram(testing.allocator, "main", 1);
    defer freeTackyProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try testing.expectEqual(AsmUnaryOperator.NEG, gen.convertUnaryOperator(.NEGATE));
    try testing.expectEqual(AsmUnaryOperator.NOT, gen.convertUnaryOperator(.COMPLEMENT));
}

test "convertOperand constant and var" {
    var prog = try makeReturnProgram(testing.allocator, "main", 1);
    defer freeTackyProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    const c = gen.convertOperand(.{ .Constant = 5 });
    switch (c) {
        .Imm => |v| try testing.expectEqual(@as(i64, 5), v),
        else => return error.ExpectedImmOperand,
    }

    const v = gen.convertOperand(.{ .Var = .{ .name = "tmp.1" } });
    switch (v) {
        .Pseudo => |p| try testing.expectEqualStrings("tmp.1", p.identifier),
        else => return error.ExpectedPseudoOperand,
    }
}

test "getOrCreateStackForIdentifier reuses same slot" {
    var prog = try makeReturnProgram(testing.allocator, "main", 1);
    defer freeTackyProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    const s1 = try gen.getOrCreateStackForIdentifier("tmp.1");
    const s2 = try gen.getOrCreateStackForIdentifier("tmp.1");
    const s3 = try gen.getOrCreateStackForIdentifier("tmp.2");

    try testing.expectEqual(@as(i64, -4), s1.offset);
    try testing.expectEqual(@as(i64, -4), s2.offset);
    try testing.expectEqual(@as(i64, -8), s3.offset);
}

test "fixPseudoRegisters rewrites move pseudo operands to stack slots" {
    var prog = try makeReturnProgram(testing.allocator, "main", 1);
    defer freeTackyProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    const instr = AsmInstruction{
        .Move = .{
            .from = .{ .Pseudo = .{ .identifier = "tmp.1" } },
            .to = .{ .Pseudo = .{ .identifier = "tmp.2" } },
        },
    };

    const fixed = try gen.fixPseudoRegisters(instr);

    switch (fixed) {
        .Move => |m| {
            switch (m.from) {
                .Stack => |s| try testing.expectEqual(@as(i64, -4), s.offset),
                else => return error.ExpectedStackFrom,
            }

            switch (m.to) {
                .Stack => |s| try testing.expectEqual(@as(i64, -8), s.offset),
                else => return error.ExpectedStackTo,
            }
        },
        else => return error.ExpectedMoveInstruction,
    }
}

test "fixInvalidMoveInstr splits stack to stack move" {
    var prog = try makeReturnProgram(testing.allocator, "main", 1);
    defer freeTackyProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    const instr = AsmInstruction{
        .Move = .{
            .from = .{ .Stack = .{ .offset = -4 } },
            .to = .{ .Stack = .{ .offset = -8 } },
        },
    };

    try gen.fixInvalidMoveInstr(instr);

    try testing.expectEqual(@as(usize, 2), gen.compiledPassedInstrs.items.len);

    switch (gen.compiledPassedInstrs.items[0]) {
        .Move => |m| {
            switch (m.from) {
                .Stack => |s| try testing.expectEqual(@as(i64, -4), s.offset),
                else => return error.ExpectedStackFrom,
            }
            switch (m.to) {
                .Register => |r| try testing.expectEqual(Register.R10, r),
                else => return error.ExpectedR10Temp,
            }
        },
        else => return error.ExpectedMoveInstruction,
    }

    switch (gen.compiledPassedInstrs.items[1]) {
        .Move => |m| {
            switch (m.from) {
                .Register => |r| try testing.expectEqual(Register.R10, r),
                else => return error.ExpectedR10From,
            }
            switch (m.to) {
                .Stack => |s| try testing.expectEqual(@as(i64, -8), s.offset),
                else => return error.ExpectedStackTo,
            }
        },
        else => return error.ExpectedMoveInstruction,
    }
}

test "build lowers simple return constant" {
    var prog = try makeReturnProgram(testing.allocator, "main", 123);
    defer freeTackyProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.build();

    try testing.expect(gen.programOutput != null);

    const out = gen.programOutput.?;
    try testing.expectEqualStrings("main", out.function.name);

    // AllocateStack + movl + ret
    try testing.expectEqual(@as(usize, 3), out.function.instructions.len);

    switch (out.function.instructions[0]) {
        .AllocateStack => |a| try testing.expectEqual(@as(i64, 0), a.bytes),
        else => return error.ExpectedAllocateStack,
    }

    switch (out.function.instructions[1]) {
        .Move => |m| {
            switch (m.from) {
                .Imm => |v| try testing.expectEqual(@as(i64, 123), v),
                else => return error.ExpectedImmediateReturnValue,
            }
            switch (m.to) {
                .Register => |r| try testing.expectEqual(Register.AX, r),
                else => return error.ExpectedAXDest,
            }
        },
        else => return error.ExpectedMoveInstruction,
    }

    switch (out.function.instructions[2]) {
        .Ret => {},
        else => return error.ExpectedRetInstruction,
    }
}

test "build lowers unary negate with stack allocation" {
    var prog = try makeUnaryProgram(testing.allocator, "main", .NEGATE, 5, "tmp.1");
    defer freeTackyProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.build();

    const out = gen.programOutput.?;
    try testing.expectEqualStrings("main", out.function.name);

    // AllocateStack, mov const->stack, unary stack, mov stack->eax, ret
    try testing.expectEqual(@as(usize, 5), out.function.instructions.len);

    switch (out.function.instructions[0]) {
        .AllocateStack => |a| try testing.expectEqual(@as(i64, 4), a.bytes),
        else => return error.ExpectedAllocateStack,
    }

    switch (out.function.instructions[1]) {
        .Move => |m| {
            switch (m.from) {
                .Imm => |v| try testing.expectEqual(@as(i64, 5), v),
                else => return error.ExpectedImmediateSource,
            }
            switch (m.to) {
                .Stack => |s| try testing.expectEqual(@as(i64, -4), s.offset),
                else => return error.ExpectedStackDest,
            }
        },
        else => return error.ExpectedMoveInstruction,
    }

    switch (out.function.instructions[2]) {
        .Unary => |u| {
            try testing.expectEqual(AsmUnaryOperator.NEG, u.operator);
            switch (u.operand) {
                .Stack => |s| try testing.expectEqual(@as(i64, -4), s.offset),
                else => return error.ExpectedUnaryStackOperand,
            }
        },
        else => return error.ExpectedUnaryInstruction,
    }

    switch (out.function.instructions[3]) {
        .Move => |m| {
            switch (m.from) {
                .Stack => |s| try testing.expectEqual(@as(i64, -4), s.offset),
                else => return error.ExpectedStackReturnSource,
            }
            switch (m.to) {
                .Register => |r| try testing.expectEqual(Register.AX, r),
                else => return error.ExpectedAXReturnDest,
            }
        },
        else => return error.ExpectedMoveInstruction,
    }

    switch (out.function.instructions[4]) {
        .Ret => {},
        else => return error.ExpectedRetInstruction,
    }
}

test "build lowers unary complement with stack allocation" {
    var prog = try makeUnaryProgram(testing.allocator, "main", .COMPLEMENT, 8, "tmp.1");
    defer freeTackyProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.build();

    const out = gen.programOutput.?;

    switch (out.function.instructions[2]) {
        .Unary => |u| try testing.expectEqual(AsmUnaryOperator.NOT, u.operator),
        else => return error.ExpectedUnaryInstruction,
    }
}
