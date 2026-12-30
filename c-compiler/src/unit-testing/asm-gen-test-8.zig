// Chapter 10 assembly generation and Chapter 9 calling convention regressions.
const std = @import("std");
const testing = std.testing;

const CompilerCore = @import("compiler-core");
const SymbolTable = CompilerCore.semAnalysis.SymbolTable;
const asm_mod = CompilerCore.asmGeneration;
const tacky_mod = CompilerCore.tacky;

const AsmGeneration = asm_mod.AsmGeneration;
const AsmInstruction = asm_mod.AsmInstruction;
const Operand = asm_mod.Operand;
const Register = asm_mod.Register;

const TackyProgram = tacky_mod.TackyProgram;
const TackyFunction = tacky_mod.TackyFunction;
const TackyInstr = tacky_mod.TackyInstr;
const TackyParam = tacky_mod.TackyParam;
const TackyVal = tacky_mod.TackyVal;

var emptyFunctions = [_]tacky_mod.TackyTopLevel{};

fn emptyProgram() TackyProgram {
    return .{ .functions = &emptyFunctions };
}

fn countInstructions(
    instructions: []const AsmInstruction,
    comptime tag: std.meta.Tag(AsmInstruction),
) usize {
    var count: usize = 0;

    for (instructions) |instruction| {
        if (std.meta.activeTag(instruction) == tag) {
            count += 1;
        }
    }

    return count;
}

test "first six function parameters come from ABI registers" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var generator = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer generator.deinit();

    var params = [_]TackyParam{
        .{ .variableType = .Int, .identifier = "p0" },
        .{ .variableType = .Int, .identifier = "p1" },
        .{ .variableType = .Int, .identifier = "p2" },
        .{ .variableType = .Int, .identifier = "p3" },
        .{ .variableType = .Int, .identifier = "p4" },
        .{ .variableType = .Int, .identifier = "p5" },
    };

    try generator.genParams(&params);

    try testing.expectEqual(
        @as(usize, 6),
        generator.instructions.items.len,
    );

    const expectedRegisters = [_]Register{
        .DI, .SI, .DX, .CX, .R8, .R9,
    };

    for (generator.instructions.items, 0..) |instruction, index| {
        switch (instruction) {
            .Move => |move| {
                switch (move.from) {
                    .Register => |register| {
                        try testing.expectEqual(
                            expectedRegisters[index],
                            register,
                        );
                    },
                    else => return error.ExpectedRegisterParameter,
                }

                switch (move.to) {
                    .Pseudo => |pseudo| {
                        try testing.expectEqualStrings(
                            params[index].identifier,
                            pseudo.identifier,
                        );
                    },
                    else => return error.ExpectedPseudoDestination,
                }
            },
            else => return error.ExpectedParameterMove,
        }
    }
}

test "parameters after sixth come from caller stack" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var generator = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer generator.deinit();

    var params = [_]TackyParam{
        .{ .variableType = .Int, .identifier = "p0" },
        .{ .variableType = .Int, .identifier = "p1" },
        .{ .variableType = .Int, .identifier = "p2" },
        .{ .variableType = .Int, .identifier = "p3" },
        .{ .variableType = .Int, .identifier = "p4" },
        .{ .variableType = .Int, .identifier = "p5" },
        .{ .variableType = .Int, .identifier = "p6" },
        .{ .variableType = .Int, .identifier = "p7" },
    };

    try generator.genParams(&params);

    switch (generator.instructions.items[6]) {
        .Move => |move| switch (move.from) {
            .Stack => |slot| try testing.expectEqual(
                @as(i64, 16),
                slot.offset,
            ),
            else => return error.ExpectedFirstStackParameter,
        },
        else => return error.ExpectedParameterMove,
    }

    switch (generator.instructions.items[7]) {
        .Move => |move| switch (move.from) {
            .Stack => |slot| try testing.expectEqual(
                @as(i64, 24),
                slot.offset,
            ),
            else => return error.ExpectedSecondStackParameter,
        },
        else => return error.ExpectedParameterMove,
    }
}

test "function call with register arguments emits moves call and result move" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var generator = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer generator.deinit();

    var args = [_]TackyVal{
        .{ .Constant = 10 },
        .{ .Constant = 20 },
    };

    try generator.genFunctionCall(.{
        .identifier = "add",
        .args = &args,
        .dst = .{ .Var = .{ .name = "result.0" } },
    });
    const code = generator.instructions.items;
    try testing.expectEqual(@as(usize, 4), code.len);
    try testing.expect(code[0].Move.from.Imm == 10 and code[0].Move.to.Register == .DI);
    try testing.expect(code[1].Move.from.Imm == 20 and code[1].Move.to.Register == .SI);
    try testing.expectEqualStrings("add", code[2].Call.identifier);
    try testing.expect(code[3].Move.from.Register == .AX);
    try testing.expectEqualStrings("result.0", code[3].Move.to.Pseudo.identifier);
}

test "immediate idiv operand is legalized through R10" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var generator = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer generator.deinit();

    var output: std.ArrayList(AsmInstruction) = .empty;
    defer output.deinit(testing.allocator);

    try generator.fixBinaryOpInstrInto(.{
        .IDiv = .{ .operand = .{ .Imm = 3 } },
    }, &output);

    try testing.expectEqual(@as(usize, 2), output.items.len);

    switch (output.items[0]) {
        .Move => |move| switch (move.to) {
            .Register => |register| try testing.expectEqual(
                Register.R10,
                register,
            ),
            else => return error.ExpectedR10Destination,
        },
        else => return error.ExpectedImmediateMove,
    }

    switch (output.items[1]) {
        .IDiv => |idiv| switch (idiv.operand) {
            .Register => |register| try testing.expectEqual(
                Register.R10,
                register,
            ),
            else => return error.ExpectedRegisterDivisor,
        },
        else => return error.ExpectedIDiv,
    }
}

test "memory to memory move is legalized through R10" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var generator = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer generator.deinit();

    var output: std.ArrayList(AsmInstruction) = .empty;
    defer output.deinit(testing.allocator);

    try generator.fixInvalidMoveInstrInto(.{
        .Move = .{
            .from = .{ .Stack = .{ .offset = -4 } },
            .to = .{ .Stack = .{ .offset = -8 } },
        },
    }, &output);

    try testing.expectEqual(@as(usize, 2), output.items.len);

    switch (output.items[0]) {
        .Move => |move| {
            switch (move.from) {
                .Stack => |slot| try testing.expectEqual(
                    @as(i64, -4),
                    slot.offset,
                ),
                else => return error.ExpectedSourceStack,
            }
            switch (move.to) {
                .Register => |register| try testing.expectEqual(
                    Register.R10,
                    register,
                ),
                else => return error.ExpectedR10Scratch,
            }
        },
        else => return error.ExpectedFirstMove,
    }

    switch (output.items[1]) {
        .Move => |move| {
            switch (move.from) {
                .Register => |register| try testing.expectEqual(
                    Register.R10,
                    register,
                ),
                else => return error.ExpectedR10Source,
            }
            switch (move.to) {
                .Stack => |slot| try testing.expectEqual(
                    @as(i64, -8),
                    slot.offset,
                ),
                else => return error.ExpectedDestinationStack,
            }
        },
        else => return error.ExpectedSecondMove,
    }
}

test "same pseudo identifier reuses its stack slot" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var generator = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer generator.deinit();

    const first = try generator.getOrCreateStackForIdentifier("value.0");
    const second = try generator.getOrCreateStackForIdentifier("value.0");
    const third = try generator.getOrCreateStackForIdentifier("other.1");

    try testing.expectEqual(first.offset, second.offset);
    try testing.expectEqual(@as(i64, -4), first.offset);
    try testing.expectEqual(@as(i64, -8), third.offset);
    try testing.expectEqual(
        @as(i64, 8),
        generator.pseudoIdRegistry.stackBytesNeeded(),
    );
}

test "relational expression emits compare zero destination and setcc" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var generator = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer generator.deinit();

    try generator.genBinary(.{
        .operator = .LESS_THAN,
        .src1 = .{ .Var = .{ .name = "left" } },
        .src2 = .{ .Constant = 10 },
        .dst = .{ .Var = .{ .name = "result" } },
    });

    try testing.expectEqual(
        @as(usize, 3),
        generator.instructions.items.len,
    );

    switch (generator.instructions.items[0]) {
        .Cmp => {},
        else => return error.ExpectedCompare,
    }

    switch (generator.instructions.items[1]) {
        .Move => |move| switch (move.from) {
            .Imm => |value| try testing.expectEqual(
                @as(i64, 0),
                value,
            ),
            else => return error.ExpectedZeroInitialization,
        },
        else => return error.ExpectedResultInitialization,
    }

    switch (generator.instructions.items[2]) {
        .SetCC => |set| try testing.expectEqual(
            asm_mod.AsmCondCode.L,
            set.condCode,
        ),
        else => return error.ExpectedSetLessThan,
    }
}

test "jump if zero emits compare with zero and equal jump" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var generator = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer generator.deinit();

    try generator.genJumpIfZero(.{
        .condition = .{ .Var = .{ .name = "condition.0" } },
        .target = "false.0",
    });

    try testing.expectEqual(
        @as(usize, 2),
        generator.instructions.items.len,
    );

    switch (generator.instructions.items[0]) {
        .Cmp => |cmp| {
            switch (cmp.operand1) {
                .Imm => |value| try testing.expectEqual(
                    @as(i64, 0),
                    value,
                ),
                else => return error.ExpectedZeroComparison,
            }
            switch (cmp.operand2) {
                .Pseudo => |pseudo| try testing.expectEqualStrings(
                    "condition.0",
                    pseudo.identifier,
                ),
                else => return error.ExpectedConditionPseudo,
            }
        },
        else => return error.ExpectedCompare,
    }

    switch (generator.instructions.items[1]) {
        .JumpCC => |jump| {
            try testing.expectEqual(asm_mod.AsmCondCode.E, jump.condCode);
            try testing.expectEqualStrings("false.0", jump.identifier);
        },
        else => return error.ExpectedEqualJump,
    }
}

test "return moves value into AX then emits ret" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var generator = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer generator.deinit();

    try generator.genReturn(.{
        .val = .{ .Constant = 42 },
    });

    try testing.expectEqual(
        @as(usize, 2),
        generator.instructions.items.len,
    );

    switch (generator.instructions.items[0]) {
        .Move => |move| {
            switch (move.from) {
                .Imm => |value| try testing.expectEqual(
                    @as(i64, 42),
                    value,
                ),
                else => return error.ExpectedImmediateReturn,
            }
            switch (move.to) {
                .Register => |register| try testing.expectEqual(
                    Register.AX,
                    register,
                ),
                else => return error.ExpectedAXReturn,
            }
        },
        else => return error.ExpectedReturnMove,
    }

    switch (generator.instructions.items[1]) {
        .Ret => {},
        else => return error.ExpectedRet,
    }
}

test "pseudo valued seventh argument moves through AX before push" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var generator = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer generator.deinit();

    var args = [_]TackyVal{
        .{ .Constant = 1 },
        .{ .Constant = 2 },
        .{ .Constant = 3 },
        .{ .Constant = 4 },
        .{ .Constant = 5 },
        .{ .Constant = 6 },
        .{ .Var = .{ .name = "seventh.0" } },
    };

    try generator.genFunctionCall(.{
        .identifier = "consume_seven",
        .args = &args,
        .dst = .{ .Var = .{ .name = "result" } },
    });

    // Padding, six register moves, pseudo -> AX, push AX, call,
    // cleanup, AX -> destination.
    try testing.expectEqual(
        @as(usize, 12),
        generator.instructions.items.len,
    );

    switch (generator.instructions.items[7]) {
        .Move => |move| {
            switch (move.from) {
                .Pseudo => |pseudo| try testing.expectEqualStrings(
                    "seventh.0",
                    pseudo.identifier,
                ),
                else => return error.ExpectedPseudoStackArgument,
            }
            switch (move.to) {
                .Register => |register| try testing.expectEqual(
                    Register.AX,
                    register,
                ),
                else => return error.ExpectedAXScratch,
            }
        },
        else => return error.ExpectedStackArgumentMove,
    }

    switch (generator.instructions.items[8]) {
        .Push => |push| switch (push.operand) {
            .Register => |register| try testing.expectEqual(
                Register.AX,
                register,
            ),
            else => return error.ExpectedRegisterPush,
        },
        else => return error.ExpectedPush,
    }
}

test "zero argument call emits call and result move only" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var generator = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer generator.deinit();

    var args = [_]TackyVal{};

    try generator.genFunctionCall(.{
        .identifier = "get_value",
        .args = &args,
        .dst = .{ .Var = .{ .name = "result.0" } },
    });

    try testing.expectEqual(
        @as(usize, 2),
        generator.instructions.items.len,
    );
    try testing.expectEqual(
        @as(usize, 0),
        countInstructions(generator.instructions.items, .AllocateStack),
    );
    try testing.expectEqual(
        @as(usize, 0),
        countInstructions(generator.instructions.items, .Push),
    );
    try testing.expectEqual(
        @as(usize, 0),
        countInstructions(generator.instructions.items, .DeallocateStack),
    );

    switch (generator.instructions.items[0]) {
        .Call => |call| try testing.expectEqualStrings(
            "get_value",
            call.identifier,
        ),
        else => return error.ExpectedCall,
    }

    switch (generator.instructions.items[1]) {
        .Move => |move| {
            switch (move.from) {
                .Register => |register| try testing.expectEqual(
                    Register.AX,
                    register,
                ),
                else => return error.ExpectedAXResult,
            }
            switch (move.to) {
                .Pseudo => |pseudo| try testing.expectEqualStrings(
                    "result.0",
                    pseudo.identifier,
                ),
                else => return error.ExpectedPseudoResult,
            }
        },
        else => return error.ExpectedResultMove,
    }
}
// test "register names match one four and eight byte widths" {
//     try testing.expectEqualStrings("%al", Register.AX.toStr(1));
//     try testing.expectEqualStrings("%eax", Register.AX.toStr(4));
//     try testing.expectEqualStrings("%rax", Register.AX.toStr(8));

//     try testing.expectEqualStrings("%dil", Register.DI.toStr(1));
//     try testing.expectEqualStrings("%edi", Register.DI.toStr(4));
//     try testing.expectEqualStrings("%rdi", Register.DI.toStr(8));

//     try testing.expectEqualStrings("%sil", Register.SI.toStr(1));
//     try testing.expectEqualStrings("%esi", Register.SI.toStr(4));
//     try testing.expectEqualStrings("%rsi", Register.SI.toStr(8));
// }

fn data(name: []const u8) Operand {
    return .{ .Data = .{ .identifier = name } };
}

const local_slot = Operand{ .Stack = .{ .offset = -4 } };

test "macOS data operand uses underscore and RIP relative addressing" {
    var buf: [64]u8 = undefined;
    try testing.expectEqualStrings("_counter.1(%rip)", try data("counter.1").toStr(&buf));
}

test "data operand reports insufficient buffer space" {
    var buf: [3]u8 = undefined;
    try testing.expectError(error.NoSpaceLeft, data("counter").toStr(&buf));
}

test "empty translation unit builds and cleans up" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    try gen.build();
    try testing.expect(gen.programOutput.?.functions.len == 0);
}

test "static definitions retain names linkage and signed initializers" {
    var defs = [_]tacky_mod.TackyTopLevel{
        .{ .StaticVariable = .{ .identifier = "x", .global = true, .init = 0 } },
        .{ .StaticVariable = .{ .identifier = "n.2", .global = false, .init = -9 } },
    };
    const program = TackyProgram{ .functions = &defs };
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    try addStatic(&symbols, "x", true, .Tentative);
    try addStatic(&symbols, "n.2", false, .{ .Initial = -9 });
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    try gen.build();
    const out = gen.programOutput.?.functions;
    try testing.expect(out.len == 2);
    for (out, defs) |item, src| {
        try testing.expect(item == .StaticVariable);
        try testing.expectEqualStrings(src.StaticVariable.identifier, item.StaticVariable.identifier);
        try testing.expectEqual(src.StaticVariable.global, item.StaticVariable.global);
        try testing.expectEqual(src.StaticVariable.init, item.StaticVariable.init);
    }
}

test "mixed top levels keep function linkage and separate instruction streams" {
    var a = [_]TackyInstr{.{ .Return = .{ .val = .{ .Constant = 7 } } }};
    var b = [_]TackyInstr{.{ .Return = .{ .val = .{ .Constant = 4 } } }};
    var defs = [_]tacky_mod.TackyTopLevel{
        .{ .Function = .{ .identifier = "helper", .global = false, .params = &.{}, .body = &a } },
        .{ .StaticVariable = .{ .identifier = "x", .global = true, .init = 3 } },
        .{ .Function = .{ .identifier = "main", .global = true, .params = &.{}, .body = &b } },
    };
    const program = TackyProgram{ .functions = &defs };
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    try addStatic(&symbols, "x", true, .{ .Initial = 3 });
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    try gen.build();
    const out = gen.programOutput.?.functions;
    try testing.expect(out.len == 3);
    try testing.expect(out[0] == .Function and out[1] == .StaticVariable and out[2] == .Function);
    try testing.expectEqualStrings("x", out[1].StaticVariable.identifier);
    for ([_]usize{ 0, 2 }) |i| {
        const fun = out[i].Function;
        try testing.expectEqualStrings(defs[i].Function.identifier, fun.name);
        try testing.expect(fun.instructions.len == 3);
        try testing.expect(fun.instructions[0].AllocateStack.bytes == 0);
        try testing.expectEqual(defs[i].Function.body[0].Return.val.Constant, fun.instructions[1].Move.from.Imm);
        try testing.expect(fun.instructions[2] == .Ret);
        try testing.expectEqual(defs[i].Function.global, fun.global);
    }
}

test "data operand survives pseudo replacement without a stack slot" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    const fixed = try gen.fixPseudoRegisters(.{ .Move = .{ .from = data("x"), .to = .{ .Register = .AX } } });
    try testing.expectEqualDeep(data("x"), fixed.Move.from);
    try testing.expect(gen.pseudoIdRegistry.stackBytesNeeded() == 0);
}

test "move legalizes data and stack memory pairs through R10" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    var out: std.ArrayList(AsmInstruction) = .empty;
    defer out.deinit(testing.allocator);
    for ([_]Operand{ data("x"), local_slot, data("x") }, [_]Operand{ data("y"), data("y"), local_slot }) |src, dst| {
        out.clearRetainingCapacity();
        try gen.fixInvalidMoveInstrInto(.{ .Move = .{ .from = src, .to = dst } }, &out);
        try testing.expectEqual(@as(usize, 2), out.items.len);
        try testing.expectEqualDeep(src, out.items[0].Move.from);
        try testing.expect(out.items[0].Move.to.Register == .R10);
        try testing.expect(out.items[1].Move.from.Register == .R10);
        try testing.expectEqualDeep(dst, out.items[1].Move.to);
    }
}

test "comparison legalizes data and stack memory pairs through R10" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    var out: std.ArrayList(AsmInstruction) = .empty;
    defer out.deinit(testing.allocator);
    for ([_]Operand{ data("x"), local_slot, data("x") }, [_]Operand{ data("y"), data("y"), local_slot }) |src, dst| {
        out.clearRetainingCapacity();
        try gen.fixBinaryOpInstrInto(.{ .Cmp = .{ .operand1 = src, .operand2 = dst } }, &out);
        try testing.expectEqual(@as(usize, 2), out.items.len);
        try testing.expectEqualDeep(src, out.items[0].Move.from);
        try testing.expect(out.items[0].Move.to.Register == .R10);
        try testing.expect(out.items[1].Cmp.operand1.Register == .R10);
        try testing.expectEqualDeep(dst, out.items[1].Cmp.operand2);
    }
}

test "addition legalizes data and stack memory pairs through R10" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    var out: std.ArrayList(AsmInstruction) = .empty;
    defer out.deinit(testing.allocator);
    for ([_]Operand{ data("x"), local_slot, data("x") }, [_]Operand{ data("y"), data("y"), local_slot }) |src, dst| {
        out.clearRetainingCapacity();
        try gen.fixBinaryOpInstrInto(.{ .Binary = .{ .operator = .ADD, .operand1 = src, .operand2 = dst } }, &out);
        try testing.expectEqual(@as(usize, 2), out.items.len);
        try testing.expectEqualDeep(src, out.items[0].Move.from);
        try testing.expect(out.items[0].Move.to.Register == .R10);
        try testing.expect(out.items[1].Binary.operand1.Register == .R10);
        try testing.expectEqualDeep(dst, out.items[1].Binary.operand2);
        try testing.expect(out.items[1].Binary.operator == .ADD);
    }
}

test "subtraction legalizes data and stack memory pairs through R10" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    var out: std.ArrayList(AsmInstruction) = .empty;
    defer out.deinit(testing.allocator);
    for ([_]Operand{ data("x"), local_slot, data("x") }, [_]Operand{ data("y"), data("y"), local_slot }) |src, dst| {
        out.clearRetainingCapacity();
        try gen.fixBinaryOpInstrInto(.{ .Binary = .{ .operator = .SUBSTRACT, .operand1 = src, .operand2 = dst } }, &out);
        try testing.expectEqual(@as(usize, 2), out.items.len);
        try testing.expectEqualDeep(src, out.items[0].Move.from);
        try testing.expect(out.items[0].Move.to.Register == .R10);
        try testing.expect(out.items[1].Binary.operand1.Register == .R10);
        try testing.expectEqualDeep(dst, out.items[1].Binary.operand2);
        try testing.expect(out.items[1].Binary.operator == .SUBSTRACT);
    }
}

test "multiply into static storage uses R11 and writes back" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    var out: std.ArrayList(AsmInstruction) = .empty;
    defer out.deinit(testing.allocator);
    try gen.fixBinaryOpInstrInto(.{ .Binary = .{ .operator = .MULTIPLY, .operand1 = data("x"), .operand2 = data("y") } }, &out);
    try testing.expectEqual(@as(usize, 3), out.items.len);
    try testing.expectEqualDeep(data("y"), out.items[0].Move.from);
    try testing.expect(out.items[0].Move.to.Register == .R11);
    try testing.expect(out.items[1].Binary.operator == .MULTIPLY);
    try testing.expectEqualDeep(data("x"), out.items[1].Binary.operand1);
    try testing.expect(out.items[1].Binary.operand2.Register == .R11);
    try testing.expect(out.items[2].Move.from.Register == .R11);
    try testing.expectEqualDeep(data("y"), out.items[2].Move.to);
}

test "idiv accepts a data source without a scratch register" {
    var program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    var out: std.ArrayList(AsmInstruction) = .empty;
    defer out.deinit(testing.allocator);
    try gen.fixBinaryOpInstrInto(.{ .IDiv = .{ .operand = data("divisor") } }, &out);
    try testing.expect(out.items.len == 1);
    try testing.expectEqualDeep(data("divisor"), out.items[0].IDiv.operand);
}

test "reading a static defined after main requires no stack storage" {
    var body = [_]TackyInstr{.{ .Return = .{ .val = .{ .Var = .{ .name = "x" } } } }};
    var defs = [_]tacky_mod.TackyTopLevel{
        .{ .Function = .{ .identifier = "main", .global = true, .params = &.{}, .body = &body } },
        .{ .StaticVariable = .{ .identifier = "x", .global = false, .init = 9 } },
    };
    const program = TackyProgram{ .functions = &defs };
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    try addStatic(&symbols, "x", false, .{ .Initial = 9 });
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    try gen.build();
    const code = gen.programOutput.?.functions[0].Function.instructions;
    try testing.expectEqualDeep(data("x"), code[1].Move.from);
    try testing.expect(code[1].Move.to.Register == .AX);
    try testing.expect(code[0].AllocateStack.bytes == 0);
}

fn addStatic(symbols: *SymbolTable, name: []const u8, global: bool, initial: CompilerCore.semAnalysis.InitialValue) !void {
    try symbols.appendSym(name, .{
        .typeT = .Int,
        .attr = .{ .StaticAttr = .{ .global = global, .initialValue = initial } },
    });
}

test "extern-only symbol uses data without emitting a local definition" {
    var body = [_]TackyInstr{.{ .Return = .{ .val = .{ .Var = .{ .name = "external" } } } }};
    var defs = [_]tacky_mod.TackyTopLevel{
        .{ .Function = .{ .identifier = "main", .global = true, .params = &.{}, .body = &body } },
    };
    const program = TackyProgram{ .functions = &defs };
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    try addStatic(&symbols, "external", true, .NoInitializer);
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    try gen.build();
    const out = gen.programOutput.?.functions;
    try testing.expect(out.len == 1 and out[0] == .Function);
    const code = out[0].Function.instructions;
    try testing.expect(code.len == 3);
    try testing.expectEqualDeep(data("external"), code[1].Move.from);
    try testing.expect(code[1].Move.to.Register == .AX);
    try testing.expect(code[0].AllocateStack.bytes == 0);
}

fn pseudoOperand(name: []const u8) Operand {
    return .{ .Pseudo = .{ .identifier = name } };
}

test "tentative global destination uses data and a local source uses stack" {
    const program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    try addStatic(&symbols, "x", true, .Tentative);
    try symbols.appendSym("x.1", .{ .typeT = .Int, .attr = .LocalAttr });
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    const fixed = try gen.fixPseudoRegisters(.{ .Move = .{ .from = pseudoOperand("x.1"), .to = pseudoOperand("x") } });
    try testing.expect(fixed.Move.from == .Stack);
    try testing.expectEqualDeep(data("x"), fixed.Move.to);
    try testing.expect(gen.pseudoIdRegistry.stackBytesNeeded() == 4);
}

test "compiler temporary absent from symbols still gets a reusable stack slot" {
    const program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    const fixed = try gen.fixPseudoRegisters(.{ .Move = .{ .from = pseudoOperand("tmp.1"), .to = pseudoOperand("tmp.1") } });
    try testing.expect(fixed.Move.from == .Stack);
    try testing.expectEqualDeep(fixed.Move.from, fixed.Move.to);
    try testing.expect(gen.pseudoIdRegistry.stackBytesNeeded() == 4);
}

test "function symbol cannot be used as a variable" {
    const program = emptyProgram();
    var symbols = SymbolTable.init(testing.allocator);
    defer symbols.deinit() catch unreachable;
    try symbols.appendSym("f", .{
        .typeT = .{ .Function = .{ .paramCount = 0 } },
        .attr = .{ .FunAttr = .{ .defined = true, .global = true } },
    });
    var gen = AsmGeneration.init(testing.allocator, &program, &symbols);
    defer gen.deinit();
    try testing.expectError(error.FunctionUsedAsVariable, gen.fixPseudoRegisters(.{
        .Move = .{ .from = pseudoOperand("f"), .to = .{ .Register = .AX } },
    }));
}
