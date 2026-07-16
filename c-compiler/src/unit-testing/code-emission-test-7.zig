// Ch9 code-emission tests.
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");
const asm_mod = CompilerCore.asmGeneration;
const emission_mod = CompilerCore.codeEmission;

const CodeEmission = emission_mod.CodeEmission;

fn makeProgram(
    functionName: []const u8,
    instructions: []const asm_mod.AsmInstruction,
) !asm_mod.AsmProgram {
    const ownedInstructions = try testing.allocator.dupe(
        asm_mod.AsmInstruction,
        instructions,
    );
    errdefer testing.allocator.free(ownedInstructions);

    const functions = try testing.allocator.alloc(
        asm_mod.AsmFunction,
        1,
    );
    errdefer testing.allocator.free(functions);

    functions[0] = .{
        .name = functionName,
        .instructions = ownedInstructions,
    };

    return .{ .functions = functions };
}

fn makeTwoFunctionProgram(
    firstName: []const u8,
    firstInstructions: []const asm_mod.AsmInstruction,
    secondName: []const u8,
    secondInstructions: []const asm_mod.AsmInstruction,
) !asm_mod.AsmProgram {
    const ownedFirst = try testing.allocator.dupe(
        asm_mod.AsmInstruction,
        firstInstructions,
    );
    errdefer testing.allocator.free(ownedFirst);

    const ownedSecond = try testing.allocator.dupe(
        asm_mod.AsmInstruction,
        secondInstructions,
    );
    errdefer testing.allocator.free(ownedSecond);

    const functions = try testing.allocator.alloc(
        asm_mod.AsmFunction,
        2,
    );
    errdefer testing.allocator.free(functions);

    functions[0] = .{
        .name = firstName,
        .instructions = ownedFirst,
    };
    functions[1] = .{
        .name = secondName,
        .instructions = ownedSecond,
    };

    return .{ .functions = functions };
}

fn freeProgram(program: *asm_mod.AsmProgram) void {
    for (program.functions) |function| {
        testing.allocator.free(function.instructions);
    }

    testing.allocator.free(program.functions);
}

fn expectContains(haystack: []const u8, needle: []const u8) !void {
    try testing.expect(std.mem.indexOf(u8, haystack, needle) != null);
}

test "convertAsmCondCode maps all condition codes" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try testing.expectEqualStrings("e", emitter.convertAsmCondCode(.E));
    try testing.expectEqualStrings("ne", emitter.convertAsmCondCode(.NE));
    try testing.expectEqualStrings("l", emitter.convertAsmCondCode(.L));
    try testing.expectEqualStrings("le", emitter.convertAsmCondCode(.LE));
    try testing.expectEqualStrings("g", emitter.convertAsmCondCode(.G));
    try testing.expectEqualStrings("ge", emitter.convertAsmCondCode(.GE));
}

test "write label" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeLabelInstr(.{ .identifier = "end_Label_1" });

    try testing.expectEqualStrings(
        ".Lend_Label_1:\n",
        emitter.toStr(),
    );
}

test "write unconditional jump" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeJumpInstr(.{ .identifier = "end_Label_1" });

    try testing.expectEqualStrings(
        "    jmp .Lend_Label_1\n",
        emitter.toStr(),
    );
}

test "write conditional jump" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeJumpCCInstr(.{
        .condCode = .NE,
        .identifier = "true_Label_1",
    });

    try testing.expectEqualStrings(
        "    jne .Ltrue_Label_1\n",
        emitter.toStr(),
    );
}

test "write cmp instruction" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeCmpInstr(.{
        .operand1 = .{ .Imm = 0 },
        .operand2 = .{ .Stack = .{ .offset = -4 } },
    });

    try testing.expectEqualStrings(
        "    cmpl $0, -4(%rbp)\n",
        emitter.toStr(),
    );
}

test "write setcc to stack operand" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeSetCCInstr(.{
        .condCode = .E,
        .operand = .{ .Stack = .{ .offset = -8 } },
    });

    try testing.expectEqualStrings(
        "    sete -8(%rbp)\n",
        emitter.toStr(),
    );
}

test "write setcc to byte register" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeSetCCInstr(.{
        .condCode = .L,
        .operand = .{ .Register = .AX },
    });

    try testing.expectEqualStrings(
        "    setl %al\n",
        emitter.toStr(),
    );
}

test "write push immediate" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writePushInstr(.{
        .operand = .{ .Imm = 7 },
    });

    try testing.expectEqualStrings(
        "    pushq $7\n",
        emitter.toStr(),
    );
}

test "write push uses 64 bit register" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writePushInstr(.{
        .operand = .{ .Register = .AX },
    });

    try testing.expectEqualStrings(
        "    pushq %rax\n",
        emitter.toStr(),
    );
}

test "write push stack operand" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writePushInstr(.{
        .operand = .{ .Stack = .{ .offset = -4 } },
    });

    try testing.expectEqualStrings(
        "    pushq -4(%rbp)\n",
        emitter.toStr(),
    );
}

test "write call uses Darwin symbol prefix" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeCallInstr(.{ .identifier = "add" });

    try testing.expectEqualStrings(
        "    call _add\n",
        emitter.toStr(),
    );
}

test "write caller stack cleanup" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeDeallocateStackInstr(.{ .bytes = 16 });

    // The current emitter does not indent this instruction.
    try testing.expectEqualStrings(
        "addq $16, %rsp\n",
        emitter.toStr(),
    );
}

test "write return emits complete function epilogue" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeRetInstr(.{});

    try testing.expectEqualStrings(
        "    movq %rbp, %rsp\n" ++
            "    popq %rbp\n" ++
            "    ret\n",
        emitter.toStr(),
    );
}

test "write full function with comparison" {
    const instructions = [_]asm_mod.AsmInstruction{
        .{ .AllocateStack = .{ .bytes = 16 } },
        .{ .Cmp = .{
            .operand1 = .{ .Imm = 2 },
            .operand2 = .{ .Stack = .{ .offset = -4 } },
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

    var program = try makeProgram("main", &instructions);
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.buildCode();

    try testing.expectEqualStrings(
        \\.globl _main
        \\_main:
        \\    pushq %rbp
        \\    movq %rsp, %rbp
        \\    subq $16, %rsp
        \\    cmpl $2, -4(%rbp)
        \\    movl $0, -4(%rbp)
        \\    setl -4(%rbp)
        \\    movl -4(%rbp), %eax
        \\    movq %rbp, %rsp
        \\    popq %rbp
        \\    ret
        \\
    , emitter.toStr());
}

test "write full function call sequence" {
    const instructions = [_]asm_mod.AsmInstruction{
        .{ .AllocateStack = .{ .bytes = 16 } },
        .{ .Move = .{
            .from = .{ .Imm = 1 },
            .to = .{ .Register = .DI },
        } },
        .{ .Push = .{ .operand = .{ .Imm = 7 } } },
        .{ .Call = .{ .identifier = "callee" } },
        .{ .DeallocateStack = .{ .bytes = 8 } },
        .{ .Move = .{
            .from = .{ .Register = .AX },
            .to = .{ .Stack = .{ .offset = -4 } },
        } },
        .{ .Move = .{
            .from = .{ .Stack = .{ .offset = -4 } },
            .to = .{ .Register = .AX },
        } },
        .{ .Ret = .{} },
    };

    var program = try makeProgram("caller", &instructions);
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.buildCode();

    const code = emitter.toStr();

    try expectContains(code, ".globl _caller\n");
    try expectContains(code, "    movl $1, %edi\n");
    try expectContains(code, "    pushq $7\n");
    try expectContains(code, "    call _callee\n");
    try expectContains(code, "addq $8, %rsp\n");
    try expectContains(code, "    movl %eax, -4(%rbp)\n");
    try expectContains(code, "    ret\n");
}

test "build emits every function in program" {
    var program = try makeTwoFunctionProgram(
        "first",
        &[_]asm_mod.AsmInstruction{
            .{ .Move = .{
                .from = .{ .Imm = 1 },
                .to = .{ .Register = .AX },
            } },
            .{ .Ret = .{} },
        },
        "second",
        &[_]asm_mod.AsmInstruction{
            .{ .Move = .{
                .from = .{ .Imm = 2 },
                .to = .{ .Register = .AX },
            } },
            .{ .Ret = .{} },
        },
    );
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.buildCode();

    const code = emitter.toStr();

    try expectContains(code, ".globl _first\n");
    try expectContains(code, "_first:\n");
    try expectContains(code, ".globl _second\n");
    try expectContains(code, "_second:\n");
}

test "writeInstr dispatches chapter nine call instructions" {
    var program = try makeProgram("main", &[_]asm_mod.AsmInstruction{});
    defer freeProgram(&program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeInstr(.{
        .Push = .{ .operand = .{ .Imm = 9 } },
    });
    try emitter.writeInstr(.{
        .Call = .{ .identifier = "target" },
    });
    try emitter.writeInstr(.{
        .DeallocateStack = .{ .bytes = 8 },
    });

    try testing.expectEqualStrings(
        "    pushq $9\n" ++
            "    call _target\n" ++
            "addq $8, %rsp\n",
        emitter.toStr(),
    );
}
