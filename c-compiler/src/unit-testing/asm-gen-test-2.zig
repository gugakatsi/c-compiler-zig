// logical and rltnk ops
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");
const asm_mod = CompilerCore.asmGeneration;
const tacky_mod = CompilerCore.tacky;

const AsmGeneration = asm_mod.AsmGeneration;
const AsmInstruction = asm_mod.AsmInstruction;
const Operand = asm_mod.Operand;
const Register = asm_mod.Register;
const AsmCondCode = asm_mod.AsmCondCode;
const TackyInstr = tacky_mod.TackyInstr;

fn makeProgram(allocator: std.mem.Allocator, instrs: []const TackyInstr) !tacky_mod.TackyProgram {
    const body = try allocator.alloc(TackyInstr, instrs.len);
    @memcpy(body, instrs);

    return .{
        .function = .{
            .identifier = "main",
            .body = body,
        },
    };
}

fn freeProgram(allocator: std.mem.Allocator, program: *tacky_mod.TackyProgram) void {
    allocator.free(program.function.body);
}

test "Register toStr supports 4-byte and 1-byte names" {
    try testing.expectEqualStrings("%eax", Register.AX.toStr(4));
    try testing.expectEqualStrings("%edx", Register.DX.toStr(4));
    try testing.expectEqualStrings("%r10d", Register.R10.toStr(4));
    try testing.expectEqualStrings("%r11d", Register.R11.toStr(4));

    try testing.expectEqualStrings("%al", Register.AX.toStr(1));
    try testing.expectEqualStrings("%dl", Register.DX.toStr(1));
    try testing.expectEqualStrings("%r10b", Register.R10.toStr(1));
    try testing.expectEqualStrings("%r11b", Register.R11.toStr(1));
}

test "convertRelationOperator maps all relation operators" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try testing.expectEqual(AsmCondCode.E, try gen.convertRelationOperator(.EQUAL));
    try testing.expectEqual(AsmCondCode.NE, try gen.convertRelationOperator(.NOT_EQUAL));
    try testing.expectEqual(AsmCondCode.L, try gen.convertRelationOperator(.LESS_THAN));
    try testing.expectEqual(AsmCondCode.LE, try gen.convertRelationOperator(.LESS_OR_EQUAL));
    try testing.expectEqual(AsmCondCode.G, try gen.convertRelationOperator(.GREATER_THAN));
    try testing.expectEqual(AsmCondCode.GE, try gen.convertRelationOperator(.GREATER_OR_EQUAL));
}

test "genJump emits unconditional jump" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.genJump(.{ .target = "end_Label_1" });

    try testing.expectEqual(@as(usize, 1), gen.instructions.items.len);

    switch (gen.instructions.items[0]) {
        .Jump => |j| try testing.expectEqualStrings("end_Label_1", j.identifier),
        else => return error.ExpectedJump,
    }
}

test "genJumpIfZero emits cmp zero then JumpCC E" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.genJumpIfZero(.{
        .condition = .{ .Var = .{ .name = "tmp.1" } },
        .target = "false_Label_1",
    });

    try testing.expectEqual(@as(usize, 2), gen.instructions.items.len);

    switch (gen.instructions.items[0]) {
        .Cmp => |c| {
            switch (c.operand1) {
                .Imm => |v| try testing.expectEqual(@as(i64, 0), v),
                else => return error.ExpectedImmZero,
            }

            switch (c.operand2) {
                .Pseudo => |p| try testing.expectEqualStrings("tmp.1", p.identifier),
                else => return error.ExpectedPseudoCondition,
            }
        },
        else => return error.ExpectedCmp,
    }

    switch (gen.instructions.items[1]) {
        .JumpCC => |j| {
            try testing.expectEqual(AsmCondCode.E, j.condCode);
            try testing.expectEqualStrings("false_Label_1", j.identifier);
        },
        else => return error.ExpectedJumpCC,
    }
}

test "genJumpIfNotZero emits cmp zero then JumpCC NE" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.genJumpIfNotZero(.{
        .condition = .{ .Var = .{ .name = "tmp.1" } },
        .target = "true_Label_1",
    });

    switch (gen.instructions.items[1]) {
        .JumpCC => |j| {
            try testing.expectEqual(AsmCondCode.NE, j.condCode);
            try testing.expectEqualStrings("true_Label_1", j.identifier);
        },
        else => return error.ExpectedJumpCC,
    }
}

test "genLabel emits label instruction" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.genLabel(.{ .identifier = "end_Label_1" });

    switch (gen.instructions.items[0]) {
        .Label => |l| try testing.expectEqualStrings("end_Label_1", l.identifier),
        else => return error.ExpectedLabel,
    }
}

test "genUnary logical NOT emits cmp mov zero setcc" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.genUnary(.{
        .operator = .NOT,
        .src = .{ .Var = .{ .name = "tmp.1" } },
        .dst = .{ .Var = .{ .name = "tmp.2" } },
    });

    try testing.expectEqual(@as(usize, 3), gen.instructions.items.len);

    switch (gen.instructions.items[0]) {
        .Cmp => {},
        else => return error.ExpectedCmp,
    }

    switch (gen.instructions.items[1]) {
        .Move => |m| switch (m.from) {
            .Imm => |v| try testing.expectEqual(@as(i64, 0), v),
            else => return error.ExpectedZeroMove,
        },
        else => return error.ExpectedMove,
    }

    switch (gen.instructions.items[2]) {
        .SetCC => |s| try testing.expectEqual(AsmCondCode.E, s.condCode),
        else => return error.ExpectedSetCC,
    }
}

test "genBinary relation emits cmp move zero setcc" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    try gen.genBinary(.{
        .operator = .LESS_THAN,
        .src1 = .{ .Constant = 1 },
        .src2 = .{ .Constant = 2 },
        .dst = .{ .Var = .{ .name = "tmp.1" } },
    });

    try testing.expectEqual(@as(usize, 3), gen.instructions.items.len);

    switch (gen.instructions.items[0]) {
        .Cmp => |c| {
            // AT&T: cmpl rhs, lhs
            switch (c.operand1) {
                .Imm => |v| try testing.expectEqual(@as(i64, 2), v),
                else => return error.ExpectedRhs,
            }
            switch (c.operand2) {
                .Imm => |v| try testing.expectEqual(@as(i64, 1), v),
                else => return error.ExpectedLhs,
            }
        },
        else => return error.ExpectedCmp,
    }

    switch (gen.instructions.items[2]) {
        .SetCC => |s| try testing.expectEqual(AsmCondCode.L, s.condCode),
        else => return error.ExpectedSetCC,
    }
}

test "fixPseudoRegisters rewrites Cmp and SetCC operands" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    const fixed_cmp = try gen.fixPseudoRegisters(.{
        .Cmp = .{
            .operand1 = .{ .Pseudo = .{ .identifier = "tmp.1" } },
            .operand2 = .{ .Pseudo = .{ .identifier = "tmp.2" } },
        },
    });

    switch (fixed_cmp) {
        .Cmp => |c| {
            switch (c.operand1) {
                .Stack => |s| try testing.expectEqual(@as(i64, -4), s.offset),
                else => return error.ExpectedStack1,
            }
            switch (c.operand2) {
                .Stack => |s| try testing.expectEqual(@as(i64, -8), s.offset),
                else => return error.ExpectedStack2,
            }
        },
        else => return error.ExpectedCmp,
    }

    const fixed_set = try gen.fixPseudoRegisters(.{
        .SetCC = .{
            .condCode = .E,
            .operand = .{ .Pseudo = .{ .identifier = "tmp.2" } },
        },
    });

    switch (fixed_set) {
        .SetCC => |s| switch (s.operand) {
            .Stack => |slot| try testing.expectEqual(@as(i64, -8), slot.offset),
            else => return error.ExpectedStackSet,
        },
        else => return error.ExpectedSetCC,
    }
}

test "fixBinaryOpInstrInto rewrites cmp stack stack through R10" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    var out = std.ArrayList(AsmInstruction).empty;
    defer out.deinit(testing.allocator);

    try gen.fixBinaryOpInstrInto(.{
        .Cmp = .{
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
        .Cmp => |c| switch (c.operand1) {
            .Register => |r| try testing.expectEqual(Register.R10, r),
            else => return error.ExpectedCmpR10,
        },
        else => return error.ExpectedCmp,
    }
}

test "fixBinaryOpInstrInto rewrites cmp immediate destination through R11" {
    const instrs = [_]TackyInstr{};
    var prog = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &prog);

    var gen = AsmGeneration.init(testing.allocator, &prog);
    defer gen.deinit();

    var out = std.ArrayList(AsmInstruction).empty;
    defer out.deinit(testing.allocator);

    try gen.fixBinaryOpInstrInto(.{
        .Cmp = .{
            .operand1 = .{ .Stack = .{ .offset = -4 } },
            .operand2 = .{ .Imm = 10 },
        },
    }, &out);

    try testing.expectEqual(@as(usize, 2), out.items.len);

    switch (out.items[0]) {
        .Move => |m| switch (m.to) {
            .Register => |r| try testing.expectEqual(Register.R11, r),
            else => return error.ExpectedR11,
        },
        else => return error.ExpectedMove,
    }

    switch (out.items[1]) {
        .Cmp => |c| switch (c.operand2) {
            .Register => |r| try testing.expectEqual(Register.R11, r),
            else => return error.ExpectedCmpR11,
        },
        else => return error.ExpectedCmp,
    }
}
