const std = @import("std");

const tacky = @import("./tacky.zig");
const trees = @import("./ast.zig");

const TackyProgram = tacky.TackyProgram;
const TackyFunction = tacky.TackyFunction;
const TackyInstr = tacky.TackyInstr;
const TackyVal = tacky.TackyVal;
const TackyConst = tacky.TackyConstant;
const TackyTempVar = tacky.TackyTempVar;
const TackyUnaryOp = tacky.TackyUnaryOp;
const TackyReturn = tacky.TackyReturn;
const TackyUnaryOperator = tacky.TackyUnaryOperator;

const Tree = trees.Tree;
const Statement = trees.Statement;
const ReturnStatement = trees.ReturnStatement;
const Expr = trees.Expr;

pub const AsmProgram = struct {
    function: AsmFunction,
};

pub const AsmFunction = struct {
    name: []const u8,
    instructions: []AsmInstruction,
};

pub const AsmInstruction = union(enum) {
    Move: AsmMoveInstr,
    Ret: ReturnInstr,

    pub fn toStr(self: *const AsmInstruction, buf: []u8) ![]const u8 {
        return switch (self.*) {
            .Move => |m| m.toStr(buf),
            .Ret => |r| r.toStr(),
        };
    }
};

pub const AsmUnary = struct {
    operator: AsmUnaryOperator,
    operand: Operand,
};

pub const AllocateStack = struct {
    Int: i64,
};

pub const AsmUnaryOperator = enum { NEG, NOT };

pub const AsmMoveInstr = struct {
    from: Operand,
    to: Operand,

    pub fn toStr(self: *const AsmMoveInstr, buf: []u8) ![]const u8 {
        var from_buf: [32]u8 = undefined;
        var to_buf: [32]u8 = undefined;

        const from_str = try self.from.toStr(&from_buf);
        const to_str = try self.to.toStr(&to_buf);

        return std.fmt.bufPrint(buf, "mov {s}, {s}", .{ from_str, to_str });
    }
};

pub const ReturnInstr = struct {
    pub fn toStr(self: *const ReturnInstr) []const u8 {
        _ = self;
        return "ret";
    }
};

pub const Operand = union(enum) {
    Register: Register,
    Imm: i64,
    Pseudo: PseudoRegister,
    Stack: StackRegister,

    pub fn toStr(self: *const Operand, buf: []u8) ![]const u8 {
        return switch (self.*) {
            .Register => |reg| reg.toStr(),
            .Imm => |value| std.fmt.bufPrint(buf, "${d}", .{value}),
        };
    }
};

pub const PseudoRegister = struct {
    identifier: []const u8,
};

pub const StackRegister = struct {
    Int: i64,
};

pub const Register = enum {
    AX,
    R10,
    eax,

    pub fn toStr(self: Register) []const u8 {
        return switch (self) {
            .eax => "%eax",
            .R10 => "R10",
            .AX => "AX",
        };
    }
};

pub const AsmGeneration = struct {
    allocator: std.mem.Allocator,

    instructions: std.ArrayList(AsmInstruction) = .empty,
    tackyProgram: *const TackyProgram,
    programOutput: ?AsmProgram = null,

    pub fn init(allocator: std.mem.Allocator, tackyProgram: *const TackyProgram) AsmGeneration {
        return .{
            .allocator = allocator,
            .instructions = .empty,
            .tackyProgram = tackyProgram,
            .programOutput = null,
        };
    }

    pub fn deinit(self: *AsmGeneration) void {
        self.instructions.deinit(self.allocator);

        if (self.programOutput) |program| {
            self.allocator.free(program.function.instructions);
        }
    }

    pub fn build(self: *AsmGeneration) !void {
        const rootFun = self.ast.rootFun;

        try self.genStatement(rootFun.body);

        const instrs = try self.instructions.toOwnedSlice(self.allocator);

        self.programOutput = .{
            .function = .{
                .name = rootFun.name,
                .instructions = instrs,
            },
        };
    }

    fn genStatement(self: *AsmGeneration, stmt: Statement) !void {
        switch (stmt) {
            .Return => |ret_stmt| {
                try self.genExpr(ret_stmt.returnValue);
                try self.instructions.append(self.allocator, .{
                    .Ret = .{},
                });
            },
        }
    }

    fn genExpr(self: *AsmGeneration, expr: Expr) !void {
        switch (expr) {
            .Int => |value| {
                try self.instructions.append(self.allocator, .{
                    .Move = .{
                        .from = .{ .Imm = value },
                        .to = .{ .Register = .eax },
                    },
                });
            },
        }
    }
};

const testing = std.testing;

fn makeReturnAst(allocator: std.mem.Allocator, fun_name: []const u8, value: i64) !Tree {
    var tree = Tree.init(allocator);

    const fun = trees.Function{
        .name = fun_name,
        .body = .{
            .Return = .{
                .returnValue = .{ .Int = value },
            },
        },
    };

    tree.rootFun = fun;
    try tree.appendFunction(fun);

    return tree;
}

test "Register toStr" {
    try testing.expectEqualStrings("%eax", Register.eax.toStr());
}

test "Operand register toStr" {
    var buf: [32]u8 = undefined;
    const op = Operand{ .Register = .eax };

    const s = try op.toStr(&buf);
    try testing.expectEqualStrings("%eax", s);
}

test "Operand immediate toStr" {
    var buf: [32]u8 = undefined;
    const op = Operand{ .Imm = 42 };

    const s = try op.toStr(&buf);
    try testing.expectEqualStrings("$42", s);
}

test "ReturnInstr toStr" {
    const ret = ReturnInstr{};
    try testing.expectEqualStrings("ret", ret.toStr());
}

test "AsmMoveInstr toStr" {
    var buf: [64]u8 = undefined;

    const mov = AsmMoveInstr{
        .from = .{ .Imm = 7 },
        .to = .{ .Register = .eax },
    };

    const s = try mov.toStr(&buf);
    try testing.expectEqualStrings("mov $7, %eax", s);
}

test "AsmInstruction Move toStr" {
    var buf: [64]u8 = undefined;

    const instr = AsmInstruction{
        .Move = .{
            .from = .{ .Imm = 9 },
            .to = .{ .Register = .eax },
        },
    };

    const s = try instr.toStr(&buf);
    try testing.expectEqualStrings("mov $9, %eax", s);
}

test "AsmInstruction Ret toStr" {
    var buf: [64]u8 = undefined;

    const instr = AsmInstruction{
        .Ret = .{},
    };

    const s = try instr.toStr(&buf);
    try testing.expectEqualStrings("ret", s);
}

test "build generates mov and ret for return constant" {
    var tree = try makeReturnAst(testing.allocator, "main", 2);
    defer tree.deinit();

    var gen = AsmGeneration.init(testing.allocator, &tree);
    defer gen.deinit();

    try gen.build();

    try testing.expect(gen.programOutput != null);

    const program = gen.programOutput.?;
    try testing.expectEqualStrings("main", program.function.name);
    try testing.expectEqual(@as(usize, 2), program.function.instructions.len);

    switch (program.function.instructions[0]) {
        .Move => |mov| {
            switch (mov.from) {
                .Imm => |value| try testing.expectEqual(@as(i64, 2), value),
                else => return error.ExpectedImmediateOperand,
            }

            switch (mov.to) {
                .Register => |reg| try testing.expectEqual(Register.eax, reg),
                else => return error.ExpectedRegisterOperand,
            }
        },
        else => return error.ExpectedMoveInstruction,
    }

    switch (program.function.instructions[1]) {
        .Ret => {},
        else => return error.ExpectedRetInstruction,
    }
}

test "build generates correct instruction strings" {
    var tree = try makeReturnAst(testing.allocator, "main", 123);
    defer tree.deinit();

    var gen = AsmGeneration.init(testing.allocator, &tree);
    defer gen.deinit();

    try gen.build();

    const program = gen.programOutput.?;
    try testing.expectEqual(@as(usize, 2), program.function.instructions.len);

    var buf1: [64]u8 = undefined;
    var buf2: [64]u8 = undefined;

    const s1 = try program.function.instructions[0].toStr(&buf1);
    const s2 = try program.function.instructions[1].toStr(&buf2);

    try testing.expectEqualStrings("mov $123, %eax", s1);
    try testing.expectEqualStrings("ret", s2);
}
