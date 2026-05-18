const std = @import("std");
const testing = std.testing;

const emitter_mod = @import("./code-emmision.zig");
const asm_mod = @import("./asm-generation.zig");

const CodeEmission = emitter_mod.CodeEmission;

const AsmProgram = asm_mod.AsmProgram;
const AsmFunction = asm_mod.AsmFunction;
const AsmInstruction = asm_mod.AsmInstruction;
const AsmMoveInstr = asm_mod.AsmMoveInstr;
const ReturnInstr = asm_mod.ReturnInstr;

fn makeProgram(allocator: std.mem.Allocator, fun_name: []const u8, ret_value: i64) !AsmProgram {
    const instrs = try allocator.alloc(AsmInstruction, 2);

    instrs[0] = .{
        .Move = AsmMoveInstr{
            .from = .{ .Imm = ret_value },
            .to = .{ .Register = .eax },
        },
    };

    instrs[1] = .{
        .Ret = ReturnInstr{},
    };

    return .{
        .function = .{
            .name = fun_name,
            .instructions = instrs,
        },
    };
}

fn freeProgram(allocator: std.mem.Allocator, program: *AsmProgram) void {
    allocator.free(program.function.instructions);
}

test "init creates empty output buffer" {
    var program = try makeProgram(testing.allocator, "main", 2);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try testing.expectEqual(@as(usize, 0), emitter.asmCode.items.len);
    try testing.expectEqualStrings("", emitter.toStr());
}

test "writeMovInstr emits one indented mov line" {
    var program = try makeProgram(testing.allocator, "main", 2);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeMovInstr(program.function.instructions[0].Move);

    try testing.expectEqualStrings("    mov $2, %eax\n", emitter.toStr());
}

test "writeRetInstr emits one indented ret line" {
    var program = try makeProgram(testing.allocator, "main", 2);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeRetInstr(ReturnInstr{});

    try testing.expectEqualStrings("    ret\n", emitter.toStr());
}

test "writeInstr emits move instruction" {
    var program = try makeProgram(testing.allocator, "main", 7);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeInstr(program.function.instructions[0]);

    try testing.expectEqualStrings("    mov $7, %eax\n", emitter.toStr());
}

test "writeInstr emits ret instruction" {
    var program = try makeProgram(testing.allocator, "main", 7);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeInstr(program.function.instructions[1]);

    try testing.expectEqualStrings("    ret\n", emitter.toStr());
}

test "writeFunction emits full macOS x86_64 function text" {
    var program = try makeProgram(testing.allocator, "main", 123);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeFunction(program.function);

    try testing.expectEqualStrings(
        \\.globl _main
        \\_main:
        \\    mov $123, %eax
        \\    ret
        \\
    , emitter.toStr());

    std.debug.print("CODE {s}", .{emitter.toStr()});
}

test "writeProgram emits full program text" {
    var program = try makeProgram(testing.allocator, "main", 9);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.writeProgram(program);

    try testing.expectEqualStrings(
        \\.globl _main
        \\_main:
        \\    mov $9, %eax
        \\    ret
        \\
    , emitter.toStr());
}

test "buildCode emits full program text" {
    var program = try makeProgram(testing.allocator, "main", 42);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.buildCode();

    try testing.expectEqualStrings(
        \\.globl _main
        \\_main:
        \\    mov $42, %eax
        \\    ret
        \\
    , emitter.toStr());
}

test "buildCode preserves function name in header" {
    var program = try makeProgram(testing.allocator, "hello", 1);
    defer freeProgram(testing.allocator, &program);

    var emitter = CodeEmission.init(testing.allocator, program);
    defer emitter.deinit();

    try emitter.buildCode();

    try testing.expectEqualStrings(
        \\.globl _hello
        \\_hello:
        \\    mov $1, %eax
        \\    ret
        \\
    , emitter.toStr());
}
