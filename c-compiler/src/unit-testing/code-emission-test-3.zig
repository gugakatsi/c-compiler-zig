// logical and rltnl ops
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");
const asm_mod = CompilerCore.asmGeneration;
const tacky_mod = CompilerCore.tacky;
const emission_mod = CompilerCore.codeEmission;

const CodeEmission = emission_mod.CodeEmission;

fn makeProgram(instrs: []const asm_mod.AsmInstruction) !asm_mod.AsmProgram {
    const owned = try testing.allocator.alloc(asm_mod.AsmInstruction, instrs.len);
    @memcpy(owned, instrs);

    return .{
        .function = .{
            .name = "main",
            .instructions = owned,
        },
    };
}

fn freeProgram(program: *asm_mod.AsmProgram) void {
    testing.allocator.free(program.function.instructions);
}

test "convertAsmCondCode maps all cond codes" {
    const instrs = [_]asm_mod.AsmInstruction{};
    var program = try makeProgram(instrs[0..]);
    defer freeProgram(&program);

    var e = CodeEmission.init(testing.allocator, program);
    defer e.deinit();

    try testing.expectEqualStrings("e", e.convertAsmCondCode(.E));
    try testing.expectEqualStrings("ne", e.convertAsmCondCode(.NE));
    try testing.expectEqualStrings("l", e.convertAsmCondCode(.L));
    try testing.expectEqualStrings("le", e.convertAsmCondCode(.LE));
    try testing.expectEqualStrings("g", e.convertAsmCondCode(.G));
    try testing.expectEqualStrings("ge", e.convertAsmCondCode(.GE));
}

test "write label" {
    const instrs = [_]asm_mod.AsmInstruction{};
    var program = try makeProgram(instrs[0..]);
    defer freeProgram(&program);

    var e = CodeEmission.init(testing.allocator, program);
    defer e.deinit();

    try e.writeLabelInstr(.{ .identifier = "end_Label_1" });

    try testing.expectEqualStrings(
        ".Lend_Label_1:\n",
        e.toStr(),
    );
}

test "write unconditional jump" {
    const instrs = [_]asm_mod.AsmInstruction{};
    var program = try makeProgram(instrs[0..]);
    defer freeProgram(&program);

    var e = CodeEmission.init(testing.allocator, program);
    defer e.deinit();

    try e.writeJumpInstr(.{ .identifier = "end_Label_1" });

    try testing.expectEqualStrings(
        "    jmp .Lend_Label_1\n",
        e.toStr(),
    );
}

test "write conditional jump" {
    const instrs = [_]asm_mod.AsmInstruction{};
    var program = try makeProgram(instrs[0..]);
    defer freeProgram(&program);

    var e = CodeEmission.init(testing.allocator, program);
    defer e.deinit();

    try e.writeJumpCCInstr(.{
        .condCode = .NE,
        .identifier = "true_Label_1",
    });

    try testing.expectEqualStrings(
        "    jne .Ltrue_Label_1\n",
        e.toStr(),
    );
}

test "write cmp instruction" {
    const instrs = [_]asm_mod.AsmInstruction{};
    var program = try makeProgram(instrs[0..]);
    defer freeProgram(&program);

    var e = CodeEmission.init(testing.allocator, program);
    defer e.deinit();

    try e.writeCmpInstr(.{
        .operand1 = .{ .Imm = 0 },
        .operand2 = .{ .Stack = .{ .offset = -4 } },
    });

    try testing.expectEqualStrings(
        "    cmpl $0, -4(%rbp)\n",
        e.toStr(),
    );
}

test "write setcc to stack operand" {
    const instrs = [_]asm_mod.AsmInstruction{};
    var program = try makeProgram(instrs[0..]);
    defer freeProgram(&program);

    var e = CodeEmission.init(testing.allocator, program);
    defer e.deinit();

    try e.writeSetCCInstr(.{
        .condCode = .E,
        .operand = .{ .Stack = .{ .offset = -8 } },
    });

    try testing.expectEqualStrings(
        "    sete -8(%rbp)\n",
        e.toStr(),
    );
}

test "write setcc to byte register" {
    const instrs = [_]asm_mod.AsmInstruction{};
    var program = try makeProgram(instrs[0..]);
    defer freeProgram(&program);

    var e = CodeEmission.init(testing.allocator, program);
    defer e.deinit();

    try e.writeSetCCInstr(.{
        .condCode = .L,
        .operand = .{ .Register = .AX },
    });

    try testing.expectEqualStrings(
        "    setl %al\n",
        e.toStr(),
    );
}

test "write full function with comparison" {
    const instrs = [_]asm_mod.AsmInstruction{
        .{ .AllocateStack = .{ .bytes = 4 } },
        .{ .Cmp = .{
            .operand1 = .{ .Imm = 2 },
            .operand2 = .{ .Imm = 1 },
        } },
        .{ .Move = .{
            .from = .{ .Imm = 0 },
            .to = .{ .Stack = .{ .offset = -4 } },
        } },
        .{ .SetCC = .{
            .condCode = .L,
            .operand = .{ .Stack = .{ .offset = -4 } },
        } },
        .{ .Move = .{
            .from = .{ .Stack = .{ .offset = -4 } },
            .to = .{ .Register = .AX },
        } },
        .{ .Ret = .{} },
    };

    var program = try makeProgram(instrs[0..]);
    defer freeProgram(&program);

    var e = CodeEmission.init(testing.allocator, program);
    defer e.deinit();

    try e.buildCode();

    try testing.expectEqualStrings(
        \\.globl _main
        \\_main:
        \\    pushq %rbp
        \\    movq %rsp, %rbp
        \\    subq $4, %rsp
        \\    cmpl $2, $1
        \\    movl $0, -4(%rbp)
        \\    setl -4(%rbp)
        \\    movl -4(%rbp), %eax
        \\    movq %rbp, %rsp
        \\    popq %rbp
        \\    ret
        \\
    , e.toStr());
}
