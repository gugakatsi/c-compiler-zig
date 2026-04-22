const std = @import("std");
const testing = std.testing;

const emitter_mod = @import("./code-emission.zig");
const asm_mod = @import("./asm-generation.zig");

const CodeEmission = emitter_mod.CodeEmission;

const AsmProgram = asm_mod.AsmProgram;
const AsmFunction = asm_mod.AsmFunction;
const AsmInstruction = asm_mod.AsmInstruction;
const AsmMoveInstr = asm_mod.AsmMoveInstr;
const AsmUnary = asm_mod.AsmUnary;
const AllocateStack = asm_mod.AllocateStack;
const ReturnInstr = asm_mod.ReturnInstr;
const Operand = asm_mod.Operand;
const Register = asm_mod.Register;
const AsmUnaryOperator = asm_mod.AsmUnaryOperator;

fn makeProgram(
    allocator: std.mem.Allocator,
    fun_name: []const u8,
    instrs: []const AsmInstruction,
) !AsmProgram {
    const owned = try allocator.alloc(AsmInstruction, instrs.len);
    @memcpy(owned, instrs);

    return .{
        .function = .{
            .name = fun_name,
            .instructions = owned,
        },
    };
}

fn freeProgram(allocator: std.mem.Allocator, program: *AsmProgram) void {
    allocator.free(program.function.instructions);
}

test "init creates empty output buffer" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try testing.expectEqual(@as(usize, 0), emitter.asmCode.items.len);
    try testing.expectEqualStrings("", emitter.toStr());
}

test "convertUnaryOperator maps operators" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try testing.expectEqualStrings("negl", emitter.convertUnaryOperator(.NEG));
    try testing.expectEqualStrings("notl", emitter.convertUnaryOperator(.NOT));
}

test "writeMovInstr emits one move line" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    const mov = AsmMoveInstr{
        .from = .{ .Imm = 123 },
        .to = .{ .Register = .AX },
    };

    try emitter.writeMovInstr(mov);

    try testing.expectEqualStrings(
        "    movl $123, %eax\n",
        emitter.toStr(),
    );
}

test "writeUnaryInstr emits one unary line" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    const unary = AsmUnary{
        .operator = .NEG,
        .operand = .{ .Register = .AX },
    };

    try emitter.writeUnaryInstr(unary);

    try testing.expectEqualStrings(
        "    negl %eax\n",
        emitter.toStr(),
    );
}

test "writeAllocStack emits stack allocation line" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeAllocStack(.{ .bytes = 16 });

    try testing.expectEqualStrings(
        "    subq $16, %rsp\n",
        emitter.toStr(),
    );
}

test "writeRetInstr emits epilogue and ret" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeRetInstr(.{});

    try testing.expectEqualStrings(
        \\    movq %rbp, %rsp
        \\    popq %rbp
        \\    ret
        \\
    , emitter.toStr());
}

test "writeInstr dispatches move" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    const instr = AsmInstruction{
        .Move = .{
            .from = .{ .Imm = 7 },
            .to = .{ .Register = .AX },
        },
    };

    try emitter.writeInstr(instr);

    try testing.expectEqualStrings(
        "    movl $7, %eax\n",
        emitter.toStr(),
    );
}

test "writeInstr dispatches unary" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    const instr = AsmInstruction{
        .Unary = .{
            .operator = .NOT,
            .operand = .{ .Register = .AX },
        },
    };

    try emitter.writeInstr(instr);

    try testing.expectEqualStrings(
        "    notl %eax\n",
        emitter.toStr(),
    );
}

test "writeInstr dispatches allocate stack" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    const instr = AsmInstruction{
        .AllocateStack = .{ .bytes = 4 },
    };

    try emitter.writeInstr(instr);

    try testing.expectEqualStrings(
        "    subq $4, %rsp\n",
        emitter.toStr(),
    );
}

test "writeInstr dispatches ret" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    const instr = AsmInstruction{
        .Ret = .{},
    };

    try emitter.writeInstr(instr);

    try testing.expectEqualStrings(
        \\    movq %rbp, %rsp
        \\    popq %rbp
        \\    ret
        \\
    , emitter.toStr());
}

test "writeFunction emits full function with prologue and instructions" {
    const instrs = [_]AsmInstruction{
        .{ .AllocateStack = .{ .bytes = 4 } },
        .{ .Move = .{
            .from = .{ .Imm = 5 },
            .to = .{ .Register = .AX },
        } },
        .{ .Ret = .{} },
    };

    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeFunction(program.function);

    try testing.expectEqualStrings(
        \\.globl _main
        \\_main:
        \\    pushq %rbp
        \\    movq %rsp, %rbp
        \\    subq $4, %rsp
        \\    movl $5, %eax
        \\    movq %rbp, %rsp
        \\    popq %rbp
        \\    ret
        \\
    , emitter.toStr());
}

test "writeProgram emits whole program" {
    const instrs = [_]AsmInstruction{
        .{ .Move = .{
            .from = .{ .Imm = 123 },
            .to = .{ .Register = .AX },
        } },
        .{ .Ret = .{} },
    };

    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeProgram(program);

    try testing.expectEqualStrings(
        \\.globl _main
        \\_main:
        \\    pushq %rbp
        \\    movq %rsp, %rbp
        \\    movl $123, %eax
        \\    movq %rbp, %rsp
        \\    popq %rbp
        \\    ret
        \\
    , emitter.toStr());
}

test "buildCode emits whole program" {
    const instrs = [_]AsmInstruction{
        .{ .AllocateStack = .{ .bytes = 4 } },
        .{ .Move = .{
            .from = .{ .Imm = 5 },
            .to = .{ .Stack = .{ .offset = -4 } },
        } },
        .{ .Unary = .{
            .operator = .NEG,
            .operand = .{ .Stack = .{ .offset = -4 } },
        } },
        .{ .Move = .{
            .from = .{ .Stack = .{ .offset = -4 } },
            .to = .{ .Register = .AX },
        } },
        .{ .Ret = .{} },
    };

    var program = try makeProgram(testing.allocator, "main", &instrs);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.buildCode();

    std.debug.print("FINAL CODE {s}", .{emitter.toStr()});

    try testing.expectEqualStrings(
        \\.globl _main
        \\_main:
        \\    pushq %rbp
        \\    movq %rsp, %rbp
        \\    subq $4, %rsp
        \\    movl $5, -4(%rbp)
        \\    negl -4(%rbp)
        \\    movl -4(%rbp), %eax
        \\    movq %rbp, %rsp
        \\    popq %rbp
        \\    ret
        \\
    , emitter.toStr());
}
