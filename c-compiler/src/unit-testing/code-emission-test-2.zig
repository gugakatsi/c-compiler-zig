// BinaryOps
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");
const asm_mod = CompilerCore.asmGeneration;
const tacky_mod = CompilerCore.tacky;
const emission_mod = CompilerCore.codeEmission;

const CodeEmission = emission_mod.CodeEmission;
const AsmProgram = asm_mod.AsmProgram;
const AsmInstruction = asm_mod.AsmInstruction;
const Register = asm_mod.Register;

fn makeProgram(
    allocator: std.mem.Allocator,
    instrs: []const AsmInstruction,
) !AsmProgram {
    const owned = try allocator.alloc(AsmInstruction, instrs.len);
    @memcpy(owned, instrs);

    return .{
        .function = .{
            .name = "main",
            .instructions = owned,
        },
    };
}

fn freeProgram(allocator: std.mem.Allocator, program: *AsmProgram) void {
    allocator.free(program.function.instructions);
}

test "convertBinaryOperator maps supported binary ops" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try testing.expectEqualStrings("addl", try emitter.convertBinaryOperator(.ADD));
    try testing.expectEqualStrings("subl", try emitter.convertBinaryOperator(.SUBSTRACT));
    try testing.expectEqualStrings("imull", try emitter.convertBinaryOperator(.MULTIPLY));
}

test "convertBinaryOperator rejects divide and remainder" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try testing.expectError(
        error.CodeEmissionErrorNoStrForSuchBinaryOperatorProbablyIdiv,
        emitter.convertBinaryOperator(.DIVIDE),
    );

    try testing.expectError(
        error.CodeEmissionErrorNoStrForSuchBinaryOperatorProbablyIdiv,
        emitter.convertBinaryOperator(.REMAINDER),
    );
}

test "convertUnaryOperator maps unary ops" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try testing.expectEqualStrings("notl", emitter.convertUnaryOperator(.NOT));
    try testing.expectEqualStrings("negl", emitter.convertUnaryOperator(.NEG));
}

test "writeMovInstr emits mov line" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeMovInstr(.{
        .from = .{ .Imm = 123 },
        .to = .{ .Register = .AX },
    });

    try testing.expectEqualStrings(
        "    movl $123, %eax\n",
        emitter.toStr(),
    );
}

test "writeUnaryInstr emits unary line" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeUnaryInstr(.{
        .operator = .NEG,
        .operand = .{ .Register = .AX },
    });

    try testing.expectEqualStrings(
        "    negl %eax\n",
        emitter.toStr(),
    );
}

test "writeBinaryInstr emits add line" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeBinaryInstr(.{
        .operator = .ADD,
        .operand1 = .{ .Imm = 3 },
        .operand2 = .{ .Register = .AX },
    });

    try testing.expectEqualStrings(
        "    addl $3, %eax\n",
        emitter.toStr(),
    );
}

test "writeBinaryInstr emits multiply line" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeBinaryInstr(.{
        .operator = .MULTIPLY,
        .operand1 = .{ .Stack = .{ .offset = -4 } },
        .operand2 = .{ .Register = .R11 },
    });

    try testing.expectEqualStrings(
        "    imull -4(%rbp), %r11d\n",
        emitter.toStr(),
    );
}

test "writeIDivInstr emits idiv line" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeIDivInstr(.{
        .operand = .{ .Register = .R10 },
    });

    try testing.expectEqualStrings(
        "    idivl %r10d\n",
        emitter.toStr(),
    );
}

test "writeCdqInstr emits cdq line" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeCdqInstr();

    try testing.expectEqualStrings(
        "    cdq\n",
        emitter.toStr(),
    );
}

test "writeAllocStack emits stack allocation" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeAllocStack(.{ .bytes = 16 });

    try testing.expectEqualStrings(
        "    subq $16, %rsp\n",
        emitter.toStr(),
    );
}

test "writeRetInstr emits epilogue" {
    const instrs = [_]AsmInstruction{};
    var program = try makeProgram(testing.allocator, instrs[0..]);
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

test "writeFunction emits function prologue and instructions" {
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

    var program = try makeProgram(testing.allocator, instrs[0..]);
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
        \\    movl $5, -4(%rbp)
        \\    negl -4(%rbp)
        \\    movl -4(%rbp), %eax
        \\    movq %rbp, %rsp
        \\    popq %rbp
        \\    ret
        \\
    , emitter.toStr());
}

test "buildCode emits whole program with division sequence" {
    const instrs = [_]AsmInstruction{
        .{ .AllocateStack = .{ .bytes = 4 } },
        .{ .Move = .{
            .from = .{ .Imm = 10 },
            .to = .{ .Register = .AX },
        } },
        .{ .Cdq = {} },
        .{ .IDiv = .{ .operand = .{ .Register = .R10 } } },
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

    var program = try makeProgram(testing.allocator, instrs[0..]);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.buildCode();

    try testing.expectEqualStrings(
        \\.globl _main
        \\_main:
        \\    pushq %rbp
        \\    movq %rsp, %rbp
        \\    subq $4, %rsp
        \\    movl $10, %eax
        \\    cdq
        \\    idivl %r10d
        \\    movl %eax, -4(%rbp)
        \\    movl -4(%rbp), %eax
        \\    movq %rbp, %rsp
        \\    popq %rbp
        \\    ret
        \\
    , emitter.toStr());
}
