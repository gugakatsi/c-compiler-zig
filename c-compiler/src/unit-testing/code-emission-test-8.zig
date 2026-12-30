// Chapter 10 Darwin x86-64 code emission and Chapter 9 regressions.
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
        asm_mod.AsmTopLevel,
        1,
    );
    errdefer testing.allocator.free(functions);

    functions[0] = .{ .Function = .{
        .global = true,
        .name = functionName,
        .instructions = ownedInstructions,
    } };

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
        asm_mod.AsmTopLevel,
        2,
    );
    errdefer testing.allocator.free(functions);

    functions[0] = .{ .Function = .{
        .global = true,
        .name = firstName,
        .instructions = ownedFirst,
    } };
    functions[1] = .{ .Function = .{
        .global = true,
        .name = secondName,
        .instructions = ownedSecond,
    } };

    return .{ .functions = functions };
}

fn freeProgram(program: *asm_mod.AsmProgram) void {
    for (program.functions) |function| {
        switch (function) {
            .Function => |fun| testing.allocator.free(fun.instructions),
            .StaticVariable => {},
        }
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
        \\    .text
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

fn expectProgram(items: []asm_mod.AsmTopLevel, expected: []const u8) !void {
    var emitter = CodeEmission.init(testing.allocator, .{ .functions = items });
    defer emitter.deinit();
    try emitter.buildCode();
    try testing.expectEqualStrings(expected, emitter.toStr());
}

fn expectInstruction(instr: asm_mod.AsmInstruction, expected: []const u8) !void {
    var emitter = CodeEmission.init(testing.allocator, .{ .functions = &.{} });
    defer emitter.deinit();
    try emitter.writeInstr(instr);
    try testing.expectEqualStrings(expected, emitter.toStr());
}

fn data(name: []const u8) asm_mod.Operand {
    return .{ .Data = .{ .identifier = name } };
}

test "empty translation unit emits nothing" {
    try expectProgram(&.{}, "");
}

test "external count emits zero storage with alignment" {
    var items = [_]asm_mod.AsmTopLevel{.{ .StaticVariable = .{
        .identifier = "count",
        .global = true,
        .init = 0,
    } }};
    try expectProgram(&items, ".globl _count\n    .bss\n    .balign 4\n_count:\n    .zero 4\n");
}

test "internal counter.1 emits zero storage with alignment" {
    var items = [_]asm_mod.AsmTopLevel{.{ .StaticVariable = .{
        .identifier = "counter.1",
        .global = false,
        .init = 0,
    } }};
    try expectProgram(&items, "    .bss\n    .balign 4\n_counter.1:\n    .zero 4\n");
}

test "external answer emits initialized data with alignment" {
    var items = [_]asm_mod.AsmTopLevel{.{ .StaticVariable = .{
        .identifier = "answer",
        .global = true,
        .init = 42,
    } }};
    try expectProgram(&items, ".globl _answer\n    .data\n    .balign 4\n_answer:\n    .long 42\n");
}

test "internal limit emits initialized data with alignment" {
    var items = [_]asm_mod.AsmTopLevel{.{ .StaticVariable = .{
        .identifier = "limit",
        .global = false,
        .init = -10,
    } }};
    try expectProgram(&items, "    .data\n    .balign 4\n_limit:\n    .long -10\n");
}

test "external min emits initialized data with alignment" {
    var items = [_]asm_mod.AsmTopLevel{.{ .StaticVariable = .{
        .identifier = "min",
        .global = true,
        .init = -2147483648,
    } }};
    try expectProgram(&items, ".globl _min\n    .data\n    .balign 4\n_min:\n    .long -2147483648\n");
}

test "load extern variable without defining it" {
    try expectInstruction(.{ .Move = .{ .from = data("x"), .to = .{ .Register = .AX } } }, "    movl _x(%rip), %eax\n");
}

test "store register into static local" {
    try expectInstruction(.{ .Move = .{ .from = .{ .Register = .AX }, .to = data("n.2") } }, "    movl %eax, _n.2(%rip)\n");
}

test "write immediate to data" {
    try expectInstruction(.{ .Move = .{ .from = .{ .Imm = -7 }, .to = data("x") } }, "    movl $-7, _x(%rip)\n");
}

test "compare data with zero" {
    try expectInstruction(.{ .Cmp = .{ .operand1 = .{ .Imm = 0 }, .operand2 = data("x") } }, "    cmpl $0, _x(%rip)\n");
}

test "setcc writes byte in data" {
    try expectInstruction(.{ .SetCC = .{ .condCode = .NE, .operand = data("flag") } }, "    setne _flag(%rip)\n");
}

test "negate data in place" {
    try expectInstruction(.{ .Unary = .{ .operator = .NEG, .operand = data("x") } }, "    negl _x(%rip)\n");
}

test "divide by data operand" {
    try expectInstruction(.{ .IDiv = .{ .operand = data("x") } }, "    idivl _x(%rip)\n");
}

test "add to static variable" {
    try expectInstruction(.{ .Binary = .{ .operator = .ADD, .operand1 = .{ .Imm = 1 }, .operand2 = data("n") } }, "    addl $1, _n(%rip)\n");
}

test "multiply data into scratch register" {
    try expectInstruction(.{ .Binary = .{ .operator = .MULTIPLY, .operand1 = data("x"), .operand2 = .{ .Register = .R11 } } }, "    imull _x(%rip), %r11d\n");
}

test "mixed program restores text after data and bss and only exports main" {
    var helper = [_]asm_mod.AsmInstruction{
        .{ .Move = .{ .from = data("n"), .to = .{ .Register = .AX } } },
        .{ .Ret = .{} },
    };
    var main = [_]asm_mod.AsmInstruction{
        .{ .Call = .{ .identifier = "helper" } },
        .{ .Move = .{ .from = .{ .Register = .AX }, .to = data("result") } },
        .{ .Ret = .{} },
    };
    var items = [_]asm_mod.AsmTopLevel{
        .{ .StaticVariable = .{ .identifier = "n", .global = false, .init = 8 } },
        .{ .Function = .{ .name = "helper", .global = false, .instructions = &helper } },
        .{ .StaticVariable = .{ .identifier = "result", .global = false, .init = 0 } },
        .{ .Function = .{ .name = "main", .global = true, .instructions = &main } },
    };
    try expectProgram(&items,
        \\    .data
        \\    .balign 4
        \\_n:
        \\    .long 8
        \\    .text
        \\_helper:
        \\    pushq %rbp
        \\    movq %rsp, %rbp
        \\    movl _n(%rip), %eax
        \\    movq %rbp, %rsp
        \\    popq %rbp
        \\    ret
        \\    .bss
        \\    .balign 4
        \\_result:
        \\    .zero 4
        \\.globl _main
        \\    .text
        \\_main:
        \\    pushq %rbp
        \\    movq %rsp, %rbp
        \\    call _helper
        \\    movl %eax, _result(%rip)
        \\    movq %rbp, %rsp
        \\    popq %rbp
        \\    ret
        \\
    );
}
