// Binary ops
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");
const asm_mod = CompilerCore.asmGeneration;
const tacky_mod = CompilerCore.tacky;

const AsmGeneration = asm_mod.AsmGeneration;
const AsmInstruction = asm_mod.AsmInstruction;
const Operand = asm_mod.Operand;
const Register = asm_mod.Register;
const AsmBinaryOperator = asm_mod.AsmBinaryOperator;
const TackyProgram = tacky_mod.TackyProgram;
const TackyInstr = tacky_mod.TackyInstr;
const TackyVal = tacky_mod.TackyVal;
const TackyBinaryOperator = tacky_mod.TackyBinaryOperator;
const TackyUnaryOperator = tacky_mod.TackyUnaryOperator;

fn makeProgram(allocator: std.mem.Allocator, instrs: []const TackyInstr) !TackyProgram {
    const body = try allocator.alloc(TackyInstr, instrs.len);
    @memcpy(body, instrs);

    return .{
        .function = .{
            .identifier = "main",
            .body = body,
        },
    };
}

fn freeProgram(allocator: std.mem.Allocator, program: *TackyProgram) void {
    allocator.free(program.function.body);
}

test "Register toStr" {
    try testing.expectEqualStrings("%eax", Register.AX.toStr(4));
    try testing.expectEqualStrings("%edx", Register.DX.toStr(4));
    try testing.expectEqualStrings("%r10d", Register.R10.toStr(4));
    try testing.expectEqualStrings("%r11d", Register.R11.toStr(4));
}

test "Operand toStr immediate register pseudo stack" {
    var buf: [64]u8 = undefined;

    var imm = Operand{ .Imm = 42 };
    try testing.expectEqualStrings("$42", try imm.toStr(&buf));

    var reg = Operand{ .Register = .AX };
    try testing.expectEqualStrings("%eax", try reg.toStr(&buf));

    var pseudo = Operand{ .Pseudo = .{ .identifier = "tmp.1" } };
    try testing.expectEqualStrings("tmp.1", try pseudo.toStr(&buf));

    var stack = Operand{ .Stack = .{ .offset = -4 } };
    try testing.expectEqualStrings("-4(%rbp)", try stack.toStr(&buf));
}

test "Move toStr" {
    var buf: [64]u8 = undefined;

    const mov = asm_mod.AsmMoveInstr{
        .from = .{ .Imm = 7 },
        .to = .{ .Register = .AX },
    };

    try testing.expectEqualStrings("movl $7, %eax", try mov.toStr(&buf));
}

test "Unary toStr" {
    var buf: [64]u8 = undefined;

    const unary = asm_mod.AsmUnary{
        .operator = .NEG,
        .operand = .{ .Register = .AX },
    };

    try testing.expectEqualStrings("negl %eax", try unary.toStr(&buf));
}

test "AllocateStack toStr" {
    var buf: [64]u8 = undefined;

    const a = asm_mod.AllocateStack{ .bytes = 16 };
    try testing.expectEqualStrings("subq $16, %rsp", try a.toStr(&buf));
}

test "convertOperand constant and temp var" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    const imm = gen.convertOperand(.{ .Constant = 123 });
    switch (imm) {
        .Imm => |v| try testing.expectEqual(@as(i64, 123), v),
        else => return error.ExpectedImmediate,
    }

    const pseudo = gen.convertOperand(.{ .Var = .{ .name = "tmp.1" } });
    switch (pseudo) {
        .Pseudo => |p| try testing.expectEqualStrings("tmp.1", p.identifier),
        else => return error.ExpectedPseudo,
    }
}

test "convertUnaryOperator" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try testing.expectEqual(asm_mod.AsmUnaryOperator.NEG, gen.convertUnaryOperator(.NEGATE));
    try testing.expectEqual(asm_mod.AsmUnaryOperator.NOT, gen.convertUnaryOperator(.COMPLEMENT));
}

test "convertBinaryOperator" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try testing.expectEqual(AsmBinaryOperator.ADD, gen.convertBinaryOperator(.ADDITION));
    try testing.expectEqual(AsmBinaryOperator.SUBSTRACT, gen.convertBinaryOperator(.SUBSTRACT));
    try testing.expectEqual(AsmBinaryOperator.MULTIPLY, gen.convertBinaryOperator(.MULTIPLY));
    try testing.expectEqual(AsmBinaryOperator.DIVIDE, gen.convertBinaryOperator(.DIVIDE));
    try testing.expectEqual(AsmBinaryOperator.REMAINDER, gen.convertBinaryOperator(.REMAINDER));
}

test "genReturn emits mov to AX and ret" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.genReturn(.{ .val = .{ .Constant = 5 } });

    try testing.expectEqual(@as(usize, 2), gen.instructions.items.len);

    switch (gen.instructions.items[0]) {
        .Move => |m| {
            switch (m.from) {
                .Imm => |v| try testing.expectEqual(@as(i64, 5), v),
                else => return error.ExpectedImm,
            }
            switch (m.to) {
                .Register => |r| try testing.expectEqual(Register.AX, r),
                else => return error.ExpectedAX,
            }
        },
        else => return error.ExpectedMove,
    }

    switch (gen.instructions.items[1]) {
        .Ret => {},
        else => return error.ExpectedRet,
    }
}

test "genUnary emits mov then unary" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.genUnary(.{
        .operator = .NEGATE,
        .src = .{ .Constant = 5 },
        .dst = .{ .Var = .{ .name = "tmp.1" } },
    });

    try testing.expectEqual(@as(usize, 2), gen.instructions.items.len);

    switch (gen.instructions.items[0]) {
        .Move => |m| {
            switch (m.from) {
                .Imm => |v| try testing.expectEqual(@as(i64, 5), v),
                else => return error.ExpectedImm,
            }
            switch (m.to) {
                .Pseudo => |p| try testing.expectEqualStrings("tmp.1", p.identifier),
                else => return error.ExpectedPseudo,
            }
        },
        else => return error.ExpectedMove,
    }

    switch (gen.instructions.items[1]) {
        .Unary => |u| {
            try testing.expectEqual(asm_mod.AsmUnaryOperator.NEG, u.operator);
            switch (u.operand) {
                .Pseudo => |p| try testing.expectEqualStrings("tmp.1", p.identifier),
                else => return error.ExpectedPseudoOperand,
            }
        },
        else => return error.ExpectedUnary,
    }
}

test "genBinary add emits mov src1 to dst then binary add src2 dst" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.genBinary(.{
        .operator = .ADDITION,
        .src1 = .{ .Constant = 2 },
        .src2 = .{ .Constant = 3 },
        .dst = .{ .Var = .{ .name = "tmp.1" } },
    });

    try testing.expectEqual(@as(usize, 2), gen.instructions.items.len);

    switch (gen.instructions.items[0]) {
        .Move => |m| {
            switch (m.from) {
                .Imm => |v| try testing.expectEqual(@as(i64, 2), v),
                else => return error.ExpectedImmSrc1,
            }
            switch (m.to) {
                .Pseudo => |p| try testing.expectEqualStrings("tmp.1", p.identifier),
                else => return error.ExpectedPseudoDst,
            }
        },
        else => return error.ExpectedMove,
    }

    switch (gen.instructions.items[1]) {
        .Binary => |b| {
            try testing.expectEqual(AsmBinaryOperator.ADD, b.operator);
            switch (b.operand1) {
                .Imm => |v| try testing.expectEqual(@as(i64, 3), v),
                else => return error.ExpectedImmSrc2,
            }
            switch (b.operand2) {
                .Pseudo => |p| try testing.expectEqualStrings("tmp.1", p.identifier),
                else => return error.ExpectedPseudoDst2,
            }
        },
        else => return error.ExpectedBinary,
    }
}

test "genBinary divide emits mov AX cdq idiv mov AX to dst" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.genBinary(.{
        .operator = .DIVIDE,
        .src1 = .{ .Constant = 10 },
        .src2 = .{ .Constant = 2 },
        .dst = .{ .Var = .{ .name = "tmp.1" } },
    });

    try testing.expectEqual(@as(usize, 4), gen.instructions.items.len);

    switch (gen.instructions.items[0]) {
        .Move => |m| switch (m.to) {
            .Register => |r| try testing.expectEqual(Register.AX, r),
            else => return error.ExpectedAX,
        },
        else => return error.ExpectedMove,
    }

    switch (gen.instructions.items[1]) {
        .Cdq => {},
        else => return error.ExpectedCdq,
    }

    switch (gen.instructions.items[2]) {
        .IDiv => |d| switch (d.operand) {
            .Imm => |v| try testing.expectEqual(@as(i64, 2), v),
            else => return error.ExpectedIDivImm,
        },
        else => return error.ExpectedIDiv,
    }

    switch (gen.instructions.items[3]) {
        .Move => |m| switch (m.from) {
            .Register => |r| try testing.expectEqual(Register.AX, r),
            else => return error.ExpectedMoveFromAX,
        },
        else => return error.ExpectedMoveResult,
    }
}

test "genBinary remainder emits result from DX" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.genBinary(.{
        .operator = .REMAINDER,
        .src1 = .{ .Constant = 10 },
        .src2 = .{ .Constant = 3 },
        .dst = .{ .Var = .{ .name = "tmp.1" } },
    });

    try testing.expectEqual(@as(usize, 4), gen.instructions.items.len);

    switch (gen.instructions.items[3]) {
        .Move => |m| switch (m.from) {
            .Register => |r| try testing.expectEqual(Register.DX, r),
            else => return error.ExpectedMoveFromDX,
        },
        else => return error.ExpectedMoveResult,
    }
}

test "getOrCreateStackForIdentifier reuses slots and advances offsets" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    const a = try gen.getOrCreateStackForIdentifier("tmp.1");
    const b = try gen.getOrCreateStackForIdentifier("tmp.2");
    const a2 = try gen.getOrCreateStackForIdentifier("tmp.1");

    try testing.expectEqual(@as(i64, -4), a.offset);
    try testing.expectEqual(@as(i64, -8), b.offset);
    try testing.expectEqual(@as(i64, -4), a2.offset);
    try testing.expectEqual(@as(i64, 8), gen.pseudoIdRegistry.stackBytesNeeded());
}

test "fixPseudoRegisters rewrites move pseudo operands to stack" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    const fixed = try gen.fixPseudoRegisters(.{
        .Move = .{
            .from = .{ .Pseudo = .{ .identifier = "tmp.1" } },
            .to = .{ .Pseudo = .{ .identifier = "tmp.2" } },
        },
    });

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
        else => return error.ExpectedMove,
    }
}

test "fixInvalidMoveInstrInto splits stack to stack move through R10" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    var out = std.ArrayList(AsmInstruction).empty;
    defer out.deinit(testing.allocator);

    try gen.fixInvalidMoveInstrInto(.{
        .Move = .{
            .from = .{ .Stack = .{ .offset = -4 } },
            .to = .{ .Stack = .{ .offset = -8 } },
        },
    }, &out);

    try testing.expectEqual(@as(usize, 2), out.items.len);

    switch (out.items[0]) {
        .Move => |m| switch (m.to) {
            .Register => |r| try testing.expectEqual(Register.R10, r),
            else => return error.ExpectedR10,
        },
        else => return error.ExpectedMove1,
    }

    switch (out.items[1]) {
        .Move => |m| switch (m.from) {
            .Register => |r| try testing.expectEqual(Register.R10, r),
            else => return error.ExpectedR10From,
        },
        else => return error.ExpectedMove2,
    }
}

test "fixInvalidMoveInstrInto keeps legal move unchanged" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    var out = std.ArrayList(AsmInstruction).empty;
    defer out.deinit(testing.allocator);

    try gen.fixInvalidMoveInstrInto(.{
        .Move = .{
            .from = .{ .Imm = 5 },
            .to = .{ .Register = .AX },
        },
    }, &out);

    try testing.expectEqual(@as(usize, 1), out.items.len);

    switch (out.items[0]) {
        .Move => |m| {
            switch (m.from) {
                .Imm => |v| try testing.expectEqual(@as(i64, 5), v),
                else => return error.ExpectedImm,
            }

            switch (m.to) {
                .Register => |r| try testing.expectEqual(Register.AX, r),
                else => return error.ExpectedAX,
            }
        },
        else => return error.ExpectedMove,
    }
}

test "fixBinaryOpInstrInto rewrites idiv immediate through R10" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    var out = std.ArrayList(AsmInstruction).empty;
    defer out.deinit(testing.allocator);

    try gen.fixBinaryOpInstrInto(.{
        .IDiv = .{ .operand = .{ .Imm = 3 } },
    }, &out);

    try testing.expectEqual(@as(usize, 2), out.items.len);

    switch (out.items[0]) {
        .Move => |m| {
            switch (m.from) {
                .Imm => |v| try testing.expectEqual(@as(i64, 3), v),
                else => return error.ExpectedImm,
            }
            switch (m.to) {
                .Register => |r| try testing.expectEqual(Register.R10, r),
                else => return error.ExpectedR10,
            }
        },
        else => return error.ExpectedMove,
    }

    switch (out.items[1]) {
        .IDiv => |d| switch (d.operand) {
            .Register => |r| try testing.expectEqual(Register.R10, r),
            else => return error.ExpectedR10IDiv,
        },
        else => return error.ExpectedIDiv,
    }
}

test "fixBinaryOpInstrInto rewrites stack stack add through R10" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    var out = std.ArrayList(AsmInstruction).empty;
    defer out.deinit(testing.allocator);

    try gen.fixBinaryOpInstrInto(.{
        .Binary = .{
            .operator = .ADD,
            .operand1 = .{ .Stack = .{ .offset = -4 } },
            .operand2 = .{ .Stack = .{ .offset = -8 } },
        },
    }, &out);

    try testing.expectEqual(@as(usize, 2), out.items.len);

    switch (out.items[0]) {
        .Move => |m| switch (m.to) {
            .Register => |r| try testing.expectEqual(Register.R10, r),
            else => return error.ExpectedR10,
        },
        else => return error.ExpectedMove,
    }

    switch (out.items[1]) {
        .Binary => |b| {
            try testing.expectEqual(AsmBinaryOperator.ADD, b.operator);
            switch (b.operand1) {
                .Register => |r| try testing.expectEqual(Register.R10, r),
                else => return error.ExpectedR10Operand,
            }
        },
        else => return error.ExpectedBinary,
    }
}

test "fixBinaryOpInstrInto keeps legal binary unchanged" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    var out = std.ArrayList(AsmInstruction).empty;
    defer out.deinit(testing.allocator);

    try gen.fixBinaryOpInstrInto(.{
        .Binary = .{
            .operator = .ADD,
            .operand1 = .{ .Imm = 5 },
            .operand2 = .{ .Stack = .{ .offset = -4 } },
        },
    }, &out);

    try testing.expectEqual(@as(usize, 1), out.items.len);

    switch (out.items[0]) {
        .Binary => |b| {
            try testing.expectEqual(AsmBinaryOperator.ADD, b.operator);
        },
        else => return error.ExpectedBinary,
    }
}
