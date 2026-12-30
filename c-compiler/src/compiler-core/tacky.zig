const std = @import("std");

const tokens_mod = @import("./tokens.zig");
const trees = @import("./ast.zig");
const sem = @import("./semantic-analysis.zig");

const Tree = trees.Tree;
const Function = trees.Function;
const Statement = trees.Statement;
const ReturnStatement = trees.ReturnStatement;
const Expr = trees.Expr;
const UnaryOperand = trees.UnaryOperand;
const UnaryOperator = trees.UnaryOperator;
const BinaryOperand = trees.BinaryOperand;
const BinaryOperator = trees.BinaryOperator;
const BlockItem = trees.BlockItem;
const Var = trees.Var;
const Assignment = trees.Assignment;
const Declaration = trees.Declaration;
const IfStatement = trees.IfStatement;
const StatementId = trees.StatementId;
const ForInit = trees.ForInit;
const ExprId = trees.ExprId;
const FunctionDeclaration = trees.FunctionDeclaration;
const FunctionCall = trees.FunctionCall;
const SymbolTable = sem.SymbolTable;

const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

const TempVarRegistry = @import("./temp-registries.zig").TempVarRegistry;
const LabelVarRegistry = @import("./temp-registries.zig").LabelVarRegistry;

// program = Program(function_definition)
// function_definition = Function(identifier, 1 instruction* body)
// instruction = Return(val) | Unary(unary_operator, val src, val dst)
// val = Constant(int) | Var(identifier)
// unary_operator = Complement | Negate

pub const TackyProgram = struct {
    functions: []TackyTopLevel,
};

pub const TackyTopLevel = union(enum) { Function: TackyFunction, StaticVariable: TackyStaticVariable };

pub const TackyStaticVariable = struct {
    identifier: []const u8,
    global: bool = false,
    init: i64,
};

pub const TackyFunction = struct {
    global: bool = false,
    identifier: []const u8,
    params: []TackyParam,
    body: []TackyInstr,
};

pub const TackyInstr = union(enum) {
    Return: TackyReturn,
    Unary: TackyUnaryOp,
    BinaryOp: TackyBinaryOp,
    Copy: TackyCopy,
    Jump: TackyJump,
    JumpIfZero: TackyJumpIfZero,
    JumpIfNotZero: TackyJumpIfNotZero,
    Label: TackyLabel,
    FunCall: TackyFunCall,
};

pub const TackyNode = struct {};

pub const TackyVal = union(enum) {
    Constant: i64,
    Var: TackyTempVar,
};

pub const TackyTempVar = struct {
    name: []const u8,
};

pub const TackyBinaryOp = struct {
    operator: TackyBinaryOperator,
    src1: TackyVal,
    src2: TackyVal,
    dst: TackyVal,
};

pub const TackyUnaryOp = struct {
    operator: TackyUnaryOperator,
    src: TackyVal,
    dst: TackyVal,
};

pub const TackyReturn = struct {
    val: TackyVal,
};

pub const TackyUnaryOperator = enum {
    NOT,
    NEGATE,
    COMPLEMENT,
};

pub const TackyCopy = struct { src: TackyVal, dst: TackyVal };

pub const TackyJump = struct {
    target: []const u8,
};

pub const TackyJumpIfZero = struct {
    condition: TackyVal,
    target: []const u8,
};

pub const TackyJumpIfNotZero = struct {
    condition: TackyVal,
    target: []const u8,
};

pub const TackyLabel = struct {
    identifier: []const u8,
};

pub const TackyVarType = enum { Int, Void };

pub const TackyParam = struct {
    variableType: TackyVarType,
    identifier: []const u8,
};

pub const TackyFunCall = struct { identifier: []const u8, args: []TackyVal, dst: TackyVal };

pub const TackyBinaryOperator = enum { SUBSTRACT, ADDITION, MULTIPLY, DIVIDE, REMAINDER, AND, OR, NOT_EQUAL, EQUAL, LESS_THAN, GREATER_THAN, LESS_OR_EQUAL, GREATER_OR_EQUAL };

pub const Tacky = struct {
    allocator: std.mem.Allocator,
    arena: *std.heap.ArenaAllocator,

    globalTempVarRegistry: *TempVarRegistry,
    globalLabelVarRegistry: LabelVarRegistry,
    instructions: std.ArrayList(TackyInstr),
    tackyProgramOutput: ?TackyProgram = null,

    ast: Tree,

    pub fn init(arenaAllocator: *std.heap.ArenaAllocator, tree: Tree, tempVarRegistry: *TempVarRegistry) Tacky {
        return .{
            .arena = arenaAllocator,
            .allocator = arenaAllocator.allocator(),
            .globalTempVarRegistry = tempVarRegistry,
            .globalLabelVarRegistry = .{},
            .instructions = .empty,
            .ast = tree,
            .tackyProgramOutput = null,
        };
    }

    fn freeVal(self: *Tacky, val: TackyVal) void {
        switch (val) {
            .Var => |v| self.allocator.free(v.name),
            else => {},
        }
    }

    pub fn deinit(self: *Tacky) void {
        self.instructions.deinit(self.allocator);
    }

    // pub fn deinit(self: *Tacky) void {
    //     if (self.tackyProgramOutput) |program| {
    //         self.allocator.free(program.function.body);
    //     } else {
    //         self.instructions.deinit(self.allocator);
    //     }

    //     // self.arena.deinit();
    // }

    pub fn convertSymbolsToTacky(
        self: *Tacky,
        symbols: *SymbolTable,
        definitions: *std.ArrayList(TackyTopLevel),
    ) !void {
        var iterator = symbols.symMap.iterator();

        while (iterator.next()) |entry| {
            const identifier = entry.key_ptr.*;
            const symbol = entry.value_ptr.*;

            switch (symbol.attr) {
                .StaticAttr => |staticAttr| {
                    const initialValue: i64 =
                        switch (staticAttr.initialValue) {
                            .Initial => |value| value,
                            .Tentative => 0,
                            .NoInitializer => continue,
                        };

                    try definitions.append(self.allocator, .{
                        .StaticVariable = .{
                            .identifier = identifier,
                            .global = staticAttr.global,
                            .init = initialValue,
                        },
                    });
                },
                else => continue,
            }
        }
    }

    pub fn convertToTacky(
        self: *Tacky,
        symbols: *SymbolTable,
    ) !void {
        var definitions: std.ArrayList(TackyTopLevel) = .empty;
        defer definitions.deinit(self.allocator);

        for (self.ast.declarations.items) |declaration| {
            switch (declaration) {
                .FuncDecl => |function| {
                    if (function.body == null) continue;

                    const tackyFunction =
                        try self.convertToTackyFun(
                            function,
                            symbols,
                        );

                    try definitions.append(self.allocator, .{
                        .Function = tackyFunction,
                    });
                },

                // Handled through the symbol table.
                .VarDecl => {},
            }
        }

        try self.convertSymbolsToTacky(
            symbols,
            &definitions,
        );

        self.tackyProgramOutput = .{
            .functions = try definitions.toOwnedSlice(
                self.allocator,
            ),
        };
    }

    pub fn convertToTackyFun(
        self: *Tacky,
        function: FunctionDeclaration,
        symbols: *SymbolTable,
    ) !TackyFunction {
        const body = function.body orelse
            return error.TackyFunctionHasNoBody;

        const symbol = symbols.getSym(function.identifier) orelse
            return error.TackyMissingFunctionSymbol;

        const global = switch (symbol.attr) {
            .FunAttr => |attrs| attrs.global,
            else => return error.TackyInvalidFunctionSymbol,
        };

        try self.getInstructions(body.items);

        // C functions implicitly return 0 in this compiler subset.
        try self.instructions.append(self.allocator, .{
            .Return = .{
                .val = .{ .Constant = 0 },
            },
        });

        const instructions =
            try self.instructions.toOwnedSlice(self.allocator);

        var params: std.ArrayList(TackyParam) = .empty;
        defer params.deinit(self.allocator);

        for (function.params) |param| {
            if (param.variableType == .Void) continue;

            try params.append(self.allocator, .{
                .variableType = .Int,
                .identifier = param.identifier,
            });
        }

        return .{
            .global = global,
            .identifier = function.identifier,
            .params = try params.toOwnedSlice(self.allocator),
            .body = instructions,
        };
    }

    pub fn convertToTackyFunCall(self: *Tacky, fun: FunctionCall) !TackyVal {
        var args: std.ArrayList(TackyVal) = .empty;
        defer args.deinit(self.allocator);

        if (fun.args) |argIds| {
            for (argIds) |argId| {
                const argExpr = self.ast.getExpr(argId) orelse return error.TackyErrorNoExprWithIdDuringFunctionCall;

                const argVal = try self.exprToTackyInstrs(argExpr);
                try args.append(self.allocator, argVal);
            }
        }

        const resultName = try self.globalTempVarRegistry.getTempVarName(self.allocator);
        const result = TackyVal{ .Var = .{ .name = resultName } };

        try self.instructions.append(self.allocator, .{
            .FunCall = .{
                .identifier = fun.identifier,
                .args = try args.toOwnedSlice(self.allocator),
                .dst = result,
            },
        });

        return result;
    }

    pub fn getInstructions(self: *Tacky, blockItems: []BlockItem) !void {
        for (blockItems) |blockItem| {
            switch (blockItem) {
                .statement => |stmnt| {
                    try self.statementToTackyInstrs(stmnt);
                },
                .declaration => |declrtn| {
                    try self.declarationToTackyInstrs(declrtn);
                },
            }
        }
    }

    pub fn statementToTackyInstrs(self: *Tacky, stmnt: Statement) anyerror!void {
        switch (stmnt) {
            .Return => |retStmt| {
                const dst = try self.exprToTackyInstrs(retStmt.returnValue);
                try self.instructions.append(self.allocator, .{
                    .Return = .{ .val = dst },
                });
            },
            .Expression => |expr| {
                const innerExpr = try self.exprToTackyInstrs(expr);
                _ = innerExpr;
            },
            .If => |ifStmnt| {
                try self.ifStatementToTackyInstrs(ifStmnt);
            },
            .Compound => |compound| {
                const block = self.ast.getBlock(compound.block) orelse return error.TackyMissingBlock;
                try self.getInstructions(block.items);
            },
            .Null => {
                // nothing
            },
            .While => |whileStmnt| {
                // Label: Continue
                const continueLabelName = try self.globalLabelVarRegistry.prefixWith(self.allocator, "continue", whileStmnt.labelIdentifier); // FIXME: change wtih forElse
                const continueLabel = TackyLabel{
                    .identifier = continueLabelName,
                };
                try self.instructions.append(self.allocator, .{ .Label = continueLabel });

                // Label: Break
                const breakLabelName = try self.globalLabelVarRegistry.prefixWith(self.allocator, "break", whileStmnt.labelIdentifier); // FIXME: change wtih forElse
                const breakLabel = TackyLabel{
                    .identifier = breakLabelName,
                };

                // Instr: cond
                const condExpr = self.ast.getExpr(whileStmnt.condition) orelse return error.TackyErrorNoExprWithIdDuringIfStmnt;
                const condVal = try self.exprToTackyInstrs(condExpr);

                // JumpIfZero: V, Start
                const condName = try self.globalTempVarRegistry.getTempVarName(self.allocator); //FIXME: change with prefix if-identifier
                const condRes = TackyVal{ .Var = .{ .name = condName } };
                try self.instructions.append(self.allocator, .{ .Copy = .{ .src = condVal, .dst = condRes } });
                try self.instructions.append(self.allocator, .{ .JumpIfZero = .{ .condition = condRes, .target = breakLabel.identifier } });

                // Instr: body
                const bodyStmnt = self.ast.getStmnt(whileStmnt.body) orelse return error.TackyErrorNoStmntWithIdDuringIfStmnt;
                try self.statementToTackyInstrs(bodyStmnt);

                // Jump: continue
                try self.instructions.append(self.allocator, .{ .Jump = .{
                    .target = continueLabel.identifier,
                } });

                // Label: Break
                try self.instructions.append(self.allocator, .{ .Label = breakLabel });
            },
            .DoWhile => |whileStmnt| {
                // Label: start
                const startLabelName = try self.globalLabelVarRegistry.prefixWith(self.allocator, "start", whileStmnt.labelIdentifier); // FIXME: change wtih forElse
                const startLabel = TackyLabel{
                    .identifier = startLabelName,
                };
                try self.instructions.append(self.allocator, .{ .Label = startLabel });
                // Label: Break
                const breakLabelName = try self.globalLabelVarRegistry.prefixWith(self.allocator, "break", whileStmnt.labelIdentifier); // FIXME: change wtih forElse
                const breakLabel = TackyLabel{
                    .identifier = breakLabelName,
                };

                // Instr: body
                const bodyStmnt = self.ast.getStmnt(whileStmnt.body) orelse return error.TackyErrorNoStmntWithIdDuringIfStmnt;
                try self.statementToTackyInstrs(bodyStmnt);
                // Label: continue
                const continueLabelName = try self.globalLabelVarRegistry.prefixWith(self.allocator, "continue", whileStmnt.labelIdentifier); // FIXME: change wtih forElse
                const continueLabel = TackyLabel{
                    .identifier = continueLabelName,
                };
                try self.instructions.append(self.allocator, .{ .Label = continueLabel });
                // Instr: cond
                const condExpr = self.ast.getExpr(whileStmnt.condition) orelse return error.TackyErrorNoExprWithIdDuringIfStmnt;
                const condVal = try self.exprToTackyInstrs(condExpr);
                // JumpIfZero: V, Start
                const condName = try self.globalTempVarRegistry.getTempVarName(self.allocator); //FIXME: change with prefix if-identifier
                const condRes = TackyVal{ .Var = .{ .name = condName } };
                try self.instructions.append(self.allocator, .{ .Copy = .{ .src = condVal, .dst = condRes } });
                try self.instructions.append(self.allocator, .{ .JumpIfNotZero = .{ .condition = condRes, .target = startLabel.identifier } });
                // Label
                try self.instructions.append(self.allocator, .{ .Label = breakLabel });
            },
            .For => |forStmnt| {
                try self.forInitToInstrs(forStmnt.init);

                const startLabelName = try self.globalLabelVarRegistry.prefixWith(self.allocator, "start", forStmnt.labelIdentifier);
                const continueLabelName = try self.globalLabelVarRegistry.prefixWith(self.allocator, "continue", forStmnt.labelIdentifier);
                const breakLabelName = try self.globalLabelVarRegistry.prefixWith(self.allocator, "break", forStmnt.labelIdentifier);

                try self.instructions.append(self.allocator, .{
                    .Label = .{ .identifier = startLabelName },
                });

                if (forStmnt.condition) |condId| {
                    const condExpr = self.ast.getExpr(condId) orelse return error.TackyErrorNoExprWithIdDuringLoop;
                    const condVal = try self.exprToTackyInstrs(condExpr);

                    try self.instructions.append(self.allocator, .{
                        .JumpIfZero = .{
                            .condition = condVal,
                            .target = breakLabelName,
                        },
                    });
                }

                const bodyStmnt = self.ast.getStmnt(forStmnt.body) orelse return error.TackyErrorNoStmntWithIdDuringLoop;

                try self.statementToTackyInstrs(bodyStmnt);

                try self.instructions.append(self.allocator, .{
                    .Label = .{ .identifier = continueLabelName },
                });

                if (forStmnt.exp) |postId| {
                    const postExpr = self.ast.getExpr(postId) orelse return error.TackyErrorNoExprWithIdDuringLoop;
                    _ = try self.exprToTackyInstrs(postExpr);
                }

                try self.instructions.append(self.allocator, .{
                    .Jump = .{ .target = startLabelName },
                });

                try self.instructions.append(self.allocator, .{
                    .Label = .{ .identifier = breakLabelName },
                });
            },
            .Break => |br| {
                const target = try self.globalLabelVarRegistry.prefixWith(self.allocator, "break", br.labelIdentifier);
                try self.instructions.append(self.allocator, .{ .Jump = .{ .target = target } });
            },
            .Continue => |cont| {
                const target = try self.globalLabelVarRegistry.prefixWith(self.allocator, "continue", cont.labelIdentifier);
                try self.instructions.append(self.allocator, .{ .Jump = .{ .target = target } });
            },
        }
    }

    pub fn forInitToInstrs(self: *Tacky, initStmnt: ForInit) anyerror!void {
        switch (initStmnt) {
            .InitExpr => |initExpr| {
                if (initExpr.expr) |exprId| {
                    const condExpr = self.ast.getExpr(exprId) orelse return error.TackyErrorNoExprWithIdDuringLoop;
                    _ = try self.exprToTackyInstrs(condExpr);
                }
            },
            .Declaration => |initDeclr| {
                try self.declarationToTackyInstrs(.{ .VarDecl = initDeclr.decl });
            },
        }
    }

    pub fn ifStatementToTackyInstrs(self: *Tacky, stmnt: IfStatement) anyerror!void {
        if (stmnt.elseStatement) |elseStatementId| {
            const expr = self.ast.getExpr(stmnt.cond) orelse return error.TackyErrorNoExprWithIdDuringIfStmnt;
            const condVal = try self.exprToTackyInstrs(expr);
            const condName = try self.globalTempVarRegistry.getTempVarName(self.allocator); //FIXME: change with prefix if-identifier
            const condRes = TackyVal{ .Var = .{ .name = condName } };
            // Else label
            const elseLabelName = try self.globalLabelVarRegistry.getLabelForFalse(self.allocator); // FIXME: change wtih forElse
            const elseLabel = TackyLabel{
                .identifier = elseLabelName,
            };
            // JumpIfZero else or continue
            try self.instructions.append(self.allocator, .{ .Copy = .{ .src = condVal, .dst = condRes } });
            try self.instructions.append(self.allocator, .{ .JumpIfZero = .{ .condition = condRes, .target = elseLabel.identifier } });
            // END LABEL
            const endLabelName = try self.globalLabelVarRegistry.getLabelForFalse(self.allocator); // FIXME: change wtih forElse
            const endLabel = TackyLabel{
                .identifier = endLabelName,
            };
            // statement of if
            const statement1 = self.ast.getStmnt(stmnt.thenStatement) orelse return error.TackyErrorNoStmntWithIdDuringIfStmnt;
            const stmnt1 = try self.statementToTackyInstrs(statement1);
            try self.instructions.append(self.allocator, .{ .Jump = .{
                .target = endLabel.identifier,
            } });
            _ = stmnt1;
            // append else label
            try self.instructions.append(self.allocator, .{ .Label = elseLabel });
            // statement for else
            const statement2 = self.ast.getStmnt(elseStatementId) orelse return error.TackyErrorNoStmntWithIdDuringIfStmnt;
            const stmnt2 = try self.statementToTackyInstrs(statement2);
            _ = stmnt2;
            // end label append
            try self.instructions.append(self.allocator, .{ .Label = endLabel });
        } else {
            const expr = self.ast.getExpr(stmnt.cond) orelse return error.TackyErrorNoExprWithIdDuringIfStmnt;
            const condVal = try self.exprToTackyInstrs(expr);
            const condName = try self.globalTempVarRegistry.getTempVarName(self.allocator); //FIXME: change with prefix if-identifier
            const condRes = TackyVal{ .Var = .{ .name = condName } };
            // EndLabel
            const endLabelName = try self.globalLabelVarRegistry.getLabelForFalse(self.allocator); // FIXME: change wtih forElse
            const endLabel = TackyLabel{
                .identifier = endLabelName,
            };
            // JumpIfZero
            try self.instructions.append(self.allocator, .{ .Copy = .{ .src = condVal, .dst = condRes } });
            try self.instructions.append(self.allocator, .{ .JumpIfZero = .{ .condition = condRes, .target = endLabel.identifier } });
            // if statement intsrs
            const statement1 = self.ast.getStmnt(stmnt.thenStatement) orelse return error.TackyErrorNoStmntWithIdDuringIfStmnt;
            const stmnt1 = try self.statementToTackyInstrs(statement1);
            _ = stmnt1;
            try self.instructions.append(self.allocator, .{ .Jump = .{
                .target = endLabel.identifier,
            } });
            // EndLabel
            try self.instructions.append(self.allocator, .{ .Label = endLabel });
        }
    }

    pub fn declarationToTackyInstrs(
        self: *Tacky,
        declaration: Declaration,
    ) anyerror!void {
        switch (declaration) {
            .VarDecl => |variable| {
                if (variable.storageClass != null) return;

                if (variable.init) |initId| {
                    const initExpr =
                        self.ast.getExpr(initId) orelse
                        return error.TackyMissingInitializer;

                    const source =
                        try self.exprToTackyInstrs(initExpr);

                    const destination = TackyVal{
                        .Var = .{
                            .name = variable.identifier,
                        },
                    };

                    try self.instructions.append(
                        self.allocator,
                        .{
                            .Copy = .{
                                .src = source,
                                .dst = destination,
                            },
                        },
                    );
                }
            },

            .FuncDecl => {},
        }
    }

    // .Var => {},
    // .Assignment => {},
    // .Return => |ret_stmt| {
    //     const dst = try self.exprToTackyInstrs(ret_stmt.returnValue);
    //     try self.instructions.append(self.allocator, .{
    //         .Return = .{ .val = dst },
    //     });
    // },

    // FIXME: fully tranform to expr ids instead of Expr copyieng or pointers!
    // FIXME: .Var = TempId(123)
    //
    pub fn exprToTackyInstrs(self: *Tacky, expr: Expr) anyerror!TackyVal {
        switch (expr) {
            .FunctionCall => |fun| {
                return try self.convertToTackyFunCall(fun);
            },
            .Int => |int| {
                return TackyVal{
                    .Constant = int,
                };
            },
            .UnaryOp => {
                const unaryExpr = self.ast.getExpr(expr.UnaryOp.expr) orelse return error.TackyErrorNoExprWithIdDuringUnaryOp;
                const src = try self.exprToTackyInstrs(unaryExpr);
                const dstName = try self.globalTempVarRegistry.getTempVarName(self.allocator);
                const dst = TackyVal{ .Var = TackyTempVar{
                    .name = dstName,
                } };
                const tackyOp = try self.convertUnaryOperator(expr.UnaryOp.operator);
                try self.instructions.append(self.allocator, .{
                    .Unary = .{
                        .operator = tackyOp,
                        .src = src,
                        .dst = dst,
                    },
                });
                return dst;
            },
            .BinaryOp => |binary| {
                // Bitwise ops

                // Short circuiting && or ||
                if (binary.operator == BinaryOperator.And) {
                    return try self.genBinaryAnd(binary);
                }

                if (binary.operator == BinaryOperator.Or) {
                    return try self.genBinaryOr(binary);
                }

                // Rest
                const leftExpr = self.ast.getExpr(expr.BinaryOp.left) orelse return error.TackyErrorNoExprWithIdDuringBinaryOp;
                const rightExpr = self.ast.getExpr(expr.BinaryOp.right) orelse return error.TackyErrorNoExprWithIdDuringBinaryOp;
                const src1 = try self.exprToTackyInstrs(leftExpr);
                const src2 = try self.exprToTackyInstrs(rightExpr);
                const dstName = try self.globalTempVarRegistry.getTempVarName(self.allocator);
                const dst = TackyVal{ .Var = TackyTempVar{
                    .name = dstName,
                } };
                const tackyOp = try self.convertBinaryOperator(expr.BinaryOp.operator);
                try self.instructions.append(self.allocator, .{
                    .BinaryOp = .{
                        .operator = tackyOp,
                        .src1 = src1,
                        .src2 = src2,
                        .dst = dst,
                    },
                });
                return dst;
            },
            .Var => |varExpr| {
                return TackyVal{
                    .Var = .{
                        .name = varExpr.identifier,
                    },
                };
            },
            .Assignment => |assigmentExpr| { // Semantic analysis stage makes sure left side is Var
                const leftExpr = self.ast.getExpr(assigmentExpr.leftExpr) orelse return error.TackyErrorNoExprWithIdDuringAssignment;
                const rightExpr = self.ast.getExpr(assigmentExpr.rightExpr) orelse return error.TackyErrorNoExprWithIdDuringAssignment;
                const result = try self.exprToTackyInstrs(rightExpr);
                const dst = try self.exprToTackyInstrs(leftExpr);
                try self.instructions.append(self.allocator, .{ .Copy = .{ .src = result, .dst = dst } });
                return dst;
            },
            .Conditional => |conditional| {
                // Results
                const resName = try self.globalTempVarRegistry.getTempVarName(self.allocator);
                const res = TackyVal{ .Var = TackyTempVar{
                    .name = resName,
                } };
                //
                const condExpr = self.ast.getExpr(conditional.condition) orelse return error.TackyErrorNoExprWithIdDuringAssignment;
                const condVal = try self.exprToTackyInstrs(condExpr);
                const condName = try self.globalTempVarRegistry.getTempVarName(self.allocator); //FIXME: change with prefix if-identifier
                const condRes = TackyVal{ .Var = .{ .name = condName } };
                // Expr2 label
                const e2LabelName = try self.globalLabelVarRegistry.getLabelForFalse(self.allocator); // FIXME: change wtih forElse
                const e2Label = TackyLabel{
                    .identifier = e2LabelName,
                };
                // End Label
                const endLabelName = try self.globalLabelVarRegistry.getLabelForEnd(self.allocator); // FIXME: change wtih forElse
                const endLabel = TackyLabel{
                    .identifier = endLabelName,
                };
                // JupmIfZero
                try self.instructions.append(self.allocator, .{ .Copy = .{ .src = condVal, .dst = condRes } });
                try self.instructions.append(self.allocator, .{ .JumpIfZero = .{ .condition = condRes, .target = e2Label.identifier } });
                // Expr1 instrs
                const e1Expr = self.ast.getExpr(conditional.leftExpr) orelse return error.TackyErrorNoExprWithIdDuringAssignment;
                const e1 = try self.exprToTackyInstrs(e1Expr);
                try self.instructions.append(self.allocator, .{ .Copy = .{ .src = e1, .dst = res } });
                try self.instructions.append(self.allocator, .{ .Jump = .{
                    .target = endLabel.identifier,
                } });
                // Append Expr2 Label
                try self.instructions.append(self.allocator, .{ .Label = e2Label });
                // Expr2 instrs
                const e2Expr = self.ast.getExpr(conditional.rightExpr) orelse return error.TackyErrorNoExprWithIdDuringAssignment;
                const e2 = try self.exprToTackyInstrs(e2Expr);
                try self.instructions.append(self.allocator, .{ .Copy = .{ .src = e2, .dst = res } });
                // EndLabel
                try self.instructions.append(self.allocator, .{ .Label = endLabel });
                return res;
            },
        }
    }

    pub fn genBinaryAnd(self: *Tacky, binary: BinaryOperand) !TackyVal {
        const leftExpr = self.ast.getExpr(binary.left) orelse return error.TackyErrorNoExprWithIdDuringBinaryOp;
        const val1 = try self.exprToTackyInstrs(leftExpr);
        // V1 results and FalseLabel
        const falseLabelName = try self.globalLabelVarRegistry.getLabelForFalse(self.allocator);
        const falseLabel = TackyLabel{
            .identifier = falseLabelName,
        };
        // V1
        const v1Name = try self.globalTempVarRegistry.getTempVarName(self.allocator);
        const v1 = TackyVal{ .Var = TackyTempVar{
            .name = v1Name,
        } };
        // Copy value of e1 into v1
        try self.instructions.append(self.allocator, .{ .Copy = .{ .src = val1, .dst = v1 } });
        // JumpIfZero
        try self.instructions.append(self.allocator, .{ .JumpIfZero = .{ .condition = v1, .target = falseLabel.identifier } });
        // E2
        const rightExpr = self.ast.getExpr(binary.right) orelse return error.TackyErrorNoExprWithIdDuringBinaryOp;
        const val2 = try self.exprToTackyInstrs(rightExpr);
        // V2 results
        const v2Name = try self.globalTempVarRegistry.getTempVarName(self.allocator);
        const v2 = TackyVal{ .Var = TackyTempVar{
            .name = v2Name,
        } };
        // Copy value of e1 into v1
        try self.instructions.append(self.allocator, .{ .Copy = .{ .src = val2, .dst = v2 } });
        // JumpIfZero
        try self.instructions.append(self.allocator, .{ .JumpIfZero = .{ .condition = v2, .target = falseLabel.identifier } });
        // EndLabel
        const endLabelName = try self.globalLabelVarRegistry.getLabelForEnd(self.allocator);
        const endLabel = TackyLabel{
            .identifier = endLabelName,
        };
        // V3 End True
        const v3Name = try self.globalTempVarRegistry.getTempVarName(self.allocator);
        const v3 = TackyVal{ .Var = TackyTempVar{
            .name = v3Name,
        } };
        // Copy for v3
        try self.instructions.append(self.allocator, .{ .Copy = .{ .src = .{ .Constant = 1 }, .dst = v3 } });
        // Uncond Jump
        try self.instructions.append(self.allocator, .{ .Jump = .{
            .target = endLabel.identifier,
        } });
        // False label append
        try self.instructions.append(self.allocator, .{ .Label = falseLabel });
        // set v3 to 0
        try self.instructions.append(self.allocator, .{ .Copy = .{ .src = .{ .Constant = 0 }, .dst = v3 } });
        // End Label
        try self.instructions.append(self.allocator, .{ .Label = endLabel });
        return v3;
    }

    pub fn genBinaryOr(self: *Tacky, binary: BinaryOperand) !TackyVal {
        const leftExpr = self.ast.getExpr(binary.left) orelse
            return error.TackyErrorNoExprWithIdDuringBinaryOp;

        const val1 = try self.exprToTackyInstrs(leftExpr);

        const trueLabelName = try self.globalLabelVarRegistry.getLabelForTrue(self.allocator);
        const trueLabel = TackyLabel{
            .identifier = trueLabelName,
        };

        const v1Name = try self.globalTempVarRegistry.getTempVarName(self.allocator);
        const v1 = TackyVal{
            .Var = .{ .name = v1Name },
        };

        try self.instructions.append(self.allocator, .{
            .Copy = .{ .src = val1, .dst = v1 },
        });

        try self.instructions.append(self.allocator, .{
            .JumpIfNotZero = .{
                .condition = v1,
                .target = trueLabel.identifier,
            },
        });

        const rightExpr = self.ast.getExpr(binary.right) orelse
            return error.TackyErrorNoExprWithIdDuringBinaryOp;

        const val2 = try self.exprToTackyInstrs(rightExpr);

        const v2Name = try self.globalTempVarRegistry.getTempVarName(self.allocator);
        const v2 = TackyVal{
            .Var = .{ .name = v2Name },
        };

        try self.instructions.append(self.allocator, .{
            .Copy = .{ .src = val2, .dst = v2 },
        });

        try self.instructions.append(self.allocator, .{
            .JumpIfNotZero = .{
                .condition = v2,
                .target = trueLabel.identifier,
            },
        });

        const endLabelName = try self.globalLabelVarRegistry.getLabelForEnd(self.allocator);
        const endLabel = TackyLabel{
            .identifier = endLabelName,
        };

        const v3Name = try self.globalTempVarRegistry.getTempVarName(self.allocator);
        const v3 = TackyVal{
            .Var = .{ .name = v3Name },
        };

        // false path
        try self.instructions.append(self.allocator, .{
            .Copy = .{ .src = .{ .Constant = 0 }, .dst = v3 },
        });

        try self.instructions.append(self.allocator, .{
            .Jump = .{
                .target = endLabel.identifier,
            },
        });

        // true path
        try self.instructions.append(self.allocator, .{
            .Label = trueLabel,
        });

        try self.instructions.append(self.allocator, .{
            .Copy = .{ .src = .{ .Constant = 1 }, .dst = v3 },
        });

        try self.instructions.append(self.allocator, .{
            .Label = endLabel,
        });

        return v3;
    }

    pub fn convertBinaryOperator(self: *Tacky, operator: BinaryOperator) !TackyBinaryOperator {
        _ = self;
        switch (operator) {
            .Add => {
                return TackyBinaryOperator.ADDITION;
            },
            .Subtract => {
                return TackyBinaryOperator.SUBSTRACT;
            },
            .Divide => {
                return TackyBinaryOperator.DIVIDE;
            },
            .Multiply => {
                return TackyBinaryOperator.MULTIPLY;
            },
            .Remainder => {
                return TackyBinaryOperator.REMAINDER;
            },
            .And => {
                return TackyBinaryOperator.AND;
            },
            .Or => {
                return TackyBinaryOperator.OR;
            },
            .Equal => {
                return TackyBinaryOperator.EQUAL;
            },
            .NotEqual => {
                return TackyBinaryOperator.NOT_EQUAL;
            },
            .LessThan => {
                return TackyBinaryOperator.LESS_THAN;
            },
            .LessOrEqual => {
                return TackyBinaryOperator.LESS_OR_EQUAL;
            },
            .GreaterThan => {
                return TackyBinaryOperator.GREATER_THAN;
            },
            .GreaterOrEqual => {
                return TackyBinaryOperator.GREATER_OR_EQUAL;
            },
        }
    }

    pub fn convertUnaryOperator(self: *Tacky, operator: UnaryOperator) !TackyUnaryOperator {
        _ = self;
        switch (operator) {
            .NOT => {
                return TackyUnaryOperator.NOT;
            },
            .COMPLEMENT => {
                return TackyUnaryOperator.COMPLEMENT;
            },
            .NEGATE => {
                return TackyUnaryOperator.NEGATE;
            },
            .DECREMENT => {
                return error.TackyErrorNoDecrementOperatorSupported;
            },
        }
    }
};
