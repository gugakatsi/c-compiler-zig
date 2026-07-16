const std = @import("std");

const utilities = @import("utilities");
const tokens_mod = @import("./tokens.zig");
const trees = @import("./ast.zig");

const Tree = trees.Tree;
const Function = trees.Function;
const FunctionDeclaration = trees.FunctionDeclaration;
const Statement = trees.Statement;
const ReturnStatement = trees.ReturnStatement;
const Expr = trees.Expr;
const UnaryOperand = trees.UnaryOperand;
const UnaryOperator = trees.UnaryOperator;
const BinaryOperand = trees.BinaryOperand;
const BinaryOperator = trees.BinaryOperator;
const BlockItem = trees.BlockItem;
const Block = trees.Block;
const BlockId = trees.BlockId;
const Var = trees.Var;
const Assignment = trees.Assignment;
const Declaration = trees.Declaration;

const FunctionParam = trees.FunctionParam;
const VariableDeclaration = trees.VariableDeclaration;

const VariableType = trees.VariableType;
const ForInit = trees.ForInit;

const StatementId = trees.StatementId;
const ExprId = trees.ExprId;

const OperatorPrecedenceHelper = tokens_mod.OperatorPrecedenceHelper;
const UuidGen = utilities.uuid.UUID;
const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

const TempVarRegistry = @import("./temp-registries.zig").TempVarRegistry;

pub const IdentifierMapEntry = struct { name: []const u8, newName: []const u8 = "newname", fromCurrentScope: bool = false, hasLinkage: bool = false };

pub const IdentifierMap = struct {
    allocator: std.mem.Allocator,
    identifierMap: std.StringHashMap(IdentifierMapEntry) = undefined,

    pub fn init(allocator: std.mem.Allocator) IdentifierMap {
        return .{
            .allocator = allocator,
            .identifierMap = .init(allocator),
        };
    }

    pub fn clone(self: *IdentifierMap, fromCurrentBlock: bool) !IdentifierMap {
        var result = IdentifierMap.init(self.allocator);

        var it = self.identifierMap.iterator();
        while (it.next()) |entry| {
            var copied = entry.value_ptr.*;
            copied.fromCurrentScope = fromCurrentBlock;
            try result.identifierMap.put(entry.key_ptr.*, copied);
        }

        return result;
    }

    pub fn deinit(self: *IdentifierMap) !void {
        self.identifierMap.deinit();
    }

    pub fn getVar(self: *IdentifierMap, identifier: []const u8) ?IdentifierMapEntry {
        return self.identifierMap.get(identifier);
    }

    pub fn appendVar(self: *IdentifierMap, identifier: []const u8, entry: IdentifierMapEntry) !void {
        try self.identifierMap.put(identifier, entry);
    }
};

pub const Type = union(enum) {
    Int,
    Function: struct {
        paramCount: usize,
        defined: bool = false,
    },
};

pub const SymbolEntry = struct {
    typeT: Type,
};

pub const SymbolTable = struct {
    allocator: std.mem.Allocator,
    symMap: std.StringHashMap(SymbolEntry) = undefined,

    pub fn init(
    allocator: std.mem.Allocator,
    ) SymbolTable {
        return .{
            .allocator = allocator,
            .symMap = std.StringHashMap(SymbolEntry).init(
                allocator,
            ),
        };
    }

    pub fn deinit(self: *IdentifierMap) !void {
        self.symMap.deinit();
    }

    pub fn getSym(self: *SymbolTable, identifier: []const u8) ?SymbolEntry {
        return self.symMap.get(identifier);
    }

    pub fn appendSym(self: *SymbolTable, identifier: []const u8, entry: SymbolEntry) !void {
        try self.symMap.put(identifier, entry);
    }

};

pub const SemanticAnalysis = struct {
    allocator: std.mem.Allocator,
    arena: *std.heap.ArenaAllocator,

    ast: Tree,
    transformedBlockItems: std.ArrayList(BlockItem) = .empty,
    transformedAst: Tree = undefined,

    identifierMap: IdentifierMap = undefined,
    symTable: SymbolTable = undefined,
    globalTempVarRegistry: *TempVarRegistry = undefined,

    pub fn init(arenaAllocator: *std.heap.ArenaAllocator, tree: Tree, tempVarRegistry: *TempVarRegistry) SemanticAnalysis {
        return .{ .arena = arenaAllocator, .allocator = arenaAllocator.allocator(), .ast = tree, .transformedBlockItems = .empty, .globalTempVarRegistry = tempVarRegistry, .IdentifierMap = IdentifierMap.init(arenaAllocator.allocator()), 
        .transformedAst = Tree.init(arenaAllocator.allocator()), .symTable = SymbolTable.init(arenaAllocator.allocator()) };
    }

    pub fn deinit(self: *SemanticAnalysis) !void {
        self.ast.deinit();
        self.transformedAst.deinit(); // DOUBLE FREE?
        try self.identifierMap.deinit();
        // self.arena.deinit();
    }

    pub fn resolve(self: *SemanticAnalysis) !void {
        for (self.ast.funs) |fun| {
            var newIdentifierMap = try self.identifierMap.clone(false);
            defer newIdentifierMap.deinit() catch unreachable;
            const funcDecl = try self.resolveFunctionDeclaration(fun, &newIdentifierMap);
            try self.transformedAst.appendFunction(funcDecl);
        }
    }

    pub fn resolveStatementLabels(self: *SemanticAnalysis) !void {
        for (self.transformedAst.rootFun.body.items) |*blockItem| {
            switch (blockItem.*) {
                .statement => |stmnt| {
                    blockItem.* = .{
                        .statement = try self.labelStatement(stmnt, null),
                    };
                },
                .declaration => {},
            }
        }
    }

    pub fn resolveBlockItem(self: *SemanticAnalysis, blockItem: BlockItem, IdentifierMap: *IdentifierMap) anyerror!BlockItem {
        return switch (blockItem) {
            .declaration => |decl| {
                return BlockItem{ .declaration = try self.resolveDeclaration(decl, IdentifierMap) };
            },
            .statement => |stmnt| {
                return BlockItem{ .statement = try self.resolveStatement(stmnt, IdentifierMap) };
            },
        };
    }

    pub fn labelStatement(
        self: *SemanticAnalysis,
        stmnt: Statement,
        currentLabel: ?[]const u8,
    ) !Statement {
        return switch (stmnt) {
            .Break => {
                const label = currentLabel orelse return error.BreakStatementOutsideOfLoop;
                return .{ .Break = .{ .labelIdentifier = label } };
            },

            .Continue => {
                const label = currentLabel orelse return error.ContinueStatementOutsideOfLoop;
                return .{ .Continue = .{ .labelIdentifier = label } };
            },

            .While => |whileStmnt| {
                const newLabel = try self.globalTempVarRegistry.getTempVarNameWithPrefix(
                    self.allocator,
                    "while",
                );

                const body = self.transformedAst.getStmnt(whileStmnt.body) orelse return error.SemAnalysisMissingStmnt;
                const labeledBody = try self.labelStatement(body, newLabel);
                try self.transformedAst.stmntStorage.put(whileStmnt.body, labeledBody);

                return .{
                    .While = .{
                        .labelIdentifier = newLabel,
                        .condition = whileStmnt.condition,
                        .body = whileStmnt.body,
                    },
                };
            },

            .DoWhile => |doWhileStmnt| {
                const newLabel = try self.globalTempVarRegistry.getTempVarNameWithPrefix(
                    self.allocator,
                    "dowhile",
                );

                const body = self.transformedAst.getStmnt(doWhileStmnt.body) orelse return error.SemAnalysisMissingStmnt;
                const labeledBody = try self.labelStatement(body, newLabel);
                try self.transformedAst.stmntStorage.put(doWhileStmnt.body, labeledBody);

                return .{
                    .DoWhile = .{
                        .labelIdentifier = newLabel,
                        .condition = doWhileStmnt.condition,
                        .body = doWhileStmnt.body,
                    },
                };
            },

            .For => |forStmnt| {
                const newLabel = try self.globalTempVarRegistry.getTempVarNameWithPrefix(
                    self.allocator,
                    "for",
                );

                const body = self.transformedAst.getStmnt(forStmnt.body) orelse return error.SemAnalysisMissingStmnt;
                const labeledBody = try self.labelStatement(body, newLabel);
                try self.transformedAst.stmntStorage.put(forStmnt.body, labeledBody);

                return .{
                    .For = .{
                        .labelIdentifier = newLabel,
                        .init = forStmnt.init,
                        .condition = forStmnt.condition,
                        .exp = forStmnt.exp,
                        .body = forStmnt.body,
                    },
                };
            },

            .If => |ifStmnt| {
                const thenStmnt = self.transformedAst.getStmnt(ifStmnt.thenStatement) orelse return error.SemAnalysisMissingStmnt;
                const labeledThen = try self.labelStatement(thenStmnt, currentLabel);
                try self.transformedAst.stmntStorage.put(ifStmnt.thenStatement, labeledThen);

                if (ifStmnt.elseStatement) |elseId| {
                    const elseStmnt = self.transformedAst.getStmnt(elseId) orelse return error.SemAnalysisMissingStmnt;
                    const labeledElse = try self.labelStatement(elseStmnt, currentLabel);
                    try self.transformedAst.stmntStorage.put(elseId, labeledElse);
                }

                return stmnt;
            },

            .Compound => |compound| {
                const block = self.transformedAst.getBlock(compound.block) orelse return error.SemAnalysisMissingBlock;

                var items: std.ArrayList(BlockItem) = .empty;

                for (block.items) |item| {
                    switch (item) {
                        .statement => |inner| {
                            const labeled = try self.labelStatement(inner, currentLabel);
                            try items.append(self.allocator, .{ .statement = labeled });
                        },
                        .declaration => |decl| {
                            try items.append(self.allocator, .{ .declaration = decl });
                        },
                    }
                }

                try self.transformedAst.blockStorage.put(compound.block, .{
                    .items = try items.toOwnedSlice(self.allocator),
                });

                return stmnt;
            },

            .Return, .Null, .Expression => return stmnt,
        };
    }

    pub fn resolveDeclaration(self: *SemanticAnalysis, decl: Declaration, IdentifierMap: *IdentifierMap) anyerror!Declaration {
        switch(decl) {
            .VarDecl => |declaration| {
                if (IdentifierMap.getVar(declaration.identifier)) |entry| {
                    if (entry.fromCurrentBlock) {
                        return error.DuplicateVariableDeclaration;
                    }
                }
                const uniqueName = try self.globalTempVarRegistry.getTempVarNameWithPrefix(self.allocator, declaration.identifier);
                try IdentifierMap.appendVar(declaration.identifier, .{ .name = uniqueName, .fromCurrentBlock = true });

                const initExpr: ?ExprId = declaration.init;
                if (declaration.init) |initExpressionId| {
                    try self.resolveExprId(initExpressionId, IdentifierMap);
                }

                return .{ 
                    .VarDecl = .{
                        .identifier = uniqueName, 
                        .init = initExpr 
                    }
                };
            },
            .FuncDecl => |funcDeclr| {
                const funcDeclr = try self.resolveFunctionDeclaration(funcDeclr, IdentifierMap);
                return .{
                    .FuncDecl = funcDeclr
                }
            }
        }
    }

    pub fn resolveStatement(self: *SemanticAnalysis, stmnt: Statement, IdentifierMap: *IdentifierMap) anyerror!Statement {
        return switch (stmnt) {
            .Return => |retExpr| {
                return Statement{ .Return = .{ .returnValue = try self.resolveExpr(retExpr.returnValue, IdentifierMap) } };
            },
            .Expression => |expr| {
                return Statement{ .Expression = try self.resolveExpr(expr, IdentifierMap) };
            },
            .If => |ifStmnt| {
                try self.resolveExprId(ifStmnt.cond, IdentifierMap);
                try self.resolveStatementId(ifStmnt.thenStatement, IdentifierMap);
                if (ifStmnt.elseStatement) |elseStatementId| {
                    try self.resolveStatementId(elseStatementId, IdentifierMap);
                }
                return Statement{ .If = .{ .cond = ifStmnt.cond, .thenStatement = ifStmnt.thenStatement, .elseStatement = ifStmnt.elseStatement } };
            },
            // Loops
            .While => |whileStmnt| {
                try self.resolveExprId(whileStmnt.condition, IdentifierMap);
                try self.resolveStatementId(whileStmnt.body, IdentifierMap);
                return .{ .While = .{ .labelIdentifier = whileStmnt.labelIdentifier, .condition = whileStmnt.condition, .body = whileStmnt.body } };
            },
            .DoWhile => |doWhile| {
                try self.resolveExprId(doWhile.condition, IdentifierMap);
                try self.resolveStatementId(doWhile.body, IdentifierMap);
                return .{ .DoWhile = .{ .labelIdentifier = doWhile.labelIdentifier, .condition = doWhile.condition, .body = doWhile.body } };
            },
            .For => |forStmnt| {
                var newIdentifierMap = try IdentifierMap.clone(false);
                defer newIdentifierMap.deinit() catch unreachable;
                const initStmnt = try self.resolveForInit(forStmnt.init, &newIdentifierMap);
                try self.resolveOptionalExpr(forStmnt.condition, &newIdentifierMap);
                try self.resolveOptionalExpr(forStmnt.exp, &newIdentifierMap);
                try self.resolveStatementId(forStmnt.body, &newIdentifierMap);
                return .{ .For = .{ .labelIdentifier = forStmnt.labelIdentifier, .init = initStmnt, .condition = forStmnt.condition, .exp = forStmnt.exp, .body = forStmnt.body } };
            },
            .Break => {
                return stmnt;
            },
            .Continue => {
                return stmnt;
            },
            // End of loop
            .Null => return Statement.Null,
            .Compound => |compound| {
                var newIdentifierMap = try IdentifierMap.clone(false);
                defer newIdentifierMap.deinit() catch unreachable;
                try self.resolveBlockId(compound.block, &newIdentifierMap);
                return .{ .Compound = .{ .block = compound.block } };
            },
        };
    }

    pub fn resolveFunctionDeclaration(self: *SemanticAnalysis, decl: FunctionDeclaration, identifierMap: *IdentifierMap) anyerror!FunctionDeclaration {
        if (identifierMap.getVar(decl.identifier) != null) {
            const prevEntry = identifierMap.getVar(decl.identifier) orelse return error.NoEntryFuncDeclaration;
            if (prevEntry.fromCurrentScope and !prevEntry.hasLinkage) {
                return error.DuplicateDeclaration;
            }
        }

        // Add new name to map
        try identifierMap.appendVar(decl.identifier, .{
            .name = decl.identifier,
            .newName = decl.identifier,
            .fromCurrentScope = true,
            .hasLinkage = true
        });

        // Copy map and resolve params
        var innerMap = try IdentifierMap.clone(false);
        defer innerMap.deinit() catch unreachable;
        const newParams = try self.resolveParams(decl.params, &innerMap);

        // resolveBlock bodies
        if (decl.body) |body| {
            const newBody = try self.resolveBlock(
                body,
                &innerMap,
            );

            return .{
                .identifier = decl.identifier,
                .params = newParams,
                .body = newBody,
            };
        }

        // return
        return .{
            .identifier = decl.identifier,
            .params = newParams,
            .body = null
        }
    }

    pub fn resolveLocalFunctionDeclaration(self: *SemanticAnalysis, decl: FunctionDeclaration, identifierMap: *IdentifierMap) anyerror!FunctionDeclaration {
        // . To process a local function declaration, first
        /// check if it has a body. If it does, throw an error; otherwise, call resolve
        // _function_declaration, which we defined in Listing 9-19.
        if (decl.body) |body| {
            _ = body;
            return error.ErrorLocalFuncDeclarationWithBody;
        }

        return try self.resolveFunctionDeclaration(decl, identifierMap);
    }

    pub fn resolveParams(
        self: *SemanticAnalysis,
        params: []FunctionParam,
        identifierMap: *IdentifierMap,
    ) ![]FunctionParam {
        var out: std.ArrayList(FunctionParam) = .empty;

        for (params) |param| {
            if (param.variableType == .Void) continue;

            if (identifierMap.getVar(param.identifier)) |entry| {
                if (entry.fromCurrentScope and !entry.hasLinkage) {
                    return error.DuplicateVariableDeclaration;
                }
            }

            const uniqueName = try self.globalTempVarRegistry.getTempVarNameWithPrefix(
                self.allocator,
                param.identifier,
            );

            try identifierMap.appendVar(param.identifier, .{
                .name = uniqueName,
                .newName = uniqueName,
                .fromCurrentScope = true,
                .hasLinkage = false,
            });

            try out.append(self.allocator, .{
                .variableType = param.variableType,
                .identifier = uniqueName,
            });
        }

        return try out.toOwnedSlice(self.allocator);
    }

    pub fn resolveForInit(self: *SemanticAnalysis, initStmnt: ForInit, IdentifierMap: *IdentifierMap) anyerror!ForInit {
        switch (initStmnt) {
            .InitExpr => |initExpr| {
                try self.resolveOptionalExpr(initExpr.expr, IdentifierMap);
                return ForInit{ .InitExpr = .{ .expr = initExpr.expr } };
            },
            .Declaration => |initDeclr| {
                const declr = try self.resolveDeclaration(initDeclr.decl, IdentifierMap);
                return ForInit{ .Declaration = .{ .decl = declr } };
            },
        }
    }

    pub fn resolveOptionalExpr(self: *SemanticAnalysis, exprId: ?ExprId, IdentifierMap: *IdentifierMap) !void {
        if (exprId) |id| {
            try self.resolveExprId(id, IdentifierMap);
        }
    }

    pub fn resolveBlockId(self: *SemanticAnalysis, blockId: BlockId, IdentifierMap: *IdentifierMap) !void {
        const block = self.ast.getBlock(blockId) orelse return error.SemAnalysisMissingBlock;
        const resolved = try self.resolveBlock(block, IdentifierMap);
        try self.transformedAst.blockStorage.put(blockId, resolved);
    }

    pub fn resolveBlock(self: *SemanticAnalysis, block: Block, IdentifierMap: *IdentifierMap) anyerror!Block {
        var items: std.ArrayList(BlockItem) = .empty;
        for (block.items) |blockItem| {
            try items.append(self.allocator, try self.resolveBlockItem(blockItem, IdentifierMap));
        }
        return Block{ .items = try items.toOwnedSlice(self.allocator) };
    }

    // FIXME: maybe just return wrapper
    pub fn resolveStatementId(self: *SemanticAnalysis, statementId: StatementId, IdentifierMap: *IdentifierMap) !void {
        const stmnt = self.ast.getStmnt(statementId) orelse return error.SemAnalysisMissingStmnt;
        const resolved = try self.resolveStatement(stmnt, IdentifierMap);
        try self.transformedAst.stmntStorage.put(statementId, resolved);
    }

    pub fn resolveExprId(self: *SemanticAnalysis, exprId: ExprId, IdentifierMap: *IdentifierMap) !void {
        const expr = self.ast.getExpr(exprId) orelse return error.SemAnalysisMissingExpr;
        const resolved = try self.resolveExpr(expr, IdentifierMap);
        try self.transformedAst.exprStorage.put(exprId, resolved);
    }

    pub fn retrieveExprAndResolve(self: *SemanticAnalysis, exprId: ExprId, IdentifierMap: *IdentifierMap) anyerror!Expr {
        const expr = self.ast.getExpr(exprId) orelse return error.SemAnalysisMissingExpr;
        const resolved = try self.resolveExpr(expr, IdentifierMap);
        return resolved;
    }

    pub fn resolveExpr(self: *SemanticAnalysis, expr: Expr, IdentifierMap: *IdentifierMap) anyerror!Expr {
        return switch (expr) {
            .Assignment => |assignment| {
                const left = try self.retrieveExprAndResolve(assignment.leftExpr, IdentifierMap);
                switch (left) {
                    .Var => {},
                    else => return error.InvalidLvalue,
                }

                try self.resolveExprId(assignment.leftExpr, IdentifierMap);
                try self.resolveExprId(assignment.rightExpr, IdentifierMap);

                return Expr{
                    .Assignment = .{
                        .leftExpr = assignment.leftExpr,
                        .rightExpr = assignment.rightExpr,
                    },
                };
            },
            .Var => |varExpr| {
                const entry = IdentifierMap.getVar(varExpr.identifier) orelse return error.UndeclaredVariable;
                return .{ .Var = .{ .identifier = entry.name } };
            },
            .BinaryOp => |bin| {
                try self.resolveExprId(bin.left, IdentifierMap);
                try self.resolveExprId(bin.right, IdentifierMap);
                return expr;
            },
            .UnaryOp => |un| {
                try self.resolveExprId(un.expr, IdentifierMap);
                return expr;
            },
            .Conditional => |condtnl| {
                try self.resolveExprId(condtnl.condition, IdentifierMap);
                try self.resolveExprId(condtnl.leftExpr, IdentifierMap);
                try self.resolveExprId(condtnl.rightExpr, IdentifierMap);
                return expr;
            },
            .FunctionCall => |funcCall| {
                if (IdentifierMap.getVar(funcCall.identifier) != null) {
                    const identifier = IdentifierMap.getVar(funcCall.identifier) orelse return error.NoNewNameForFunctionCall;
                    const newName = identifier.newName;

                    if (funcCall.args) |args| {
                        for (args) |argExpId| {
                            try self.resolveExprId(argExpId, identifierMap);
                        }
                    }

                    return .{
                        .FunctionCall = .{
                            .identifier = newFunName,
                            .args = funcCall.args
                        }
                    };
                } else {
                    return error.UndeclaredFunctionCall;
                }
            },
            else => {
                return expr;
            },
        };
    }

    // Type check
    pub fn typeCheckDeclaration(self: *SemanticAnalysis, decl: Declaration, symbols: *SymbolTable) !void {
        switch(decl) {
            .VarDecl => |varDecl| {
                try self.typeCheckVariableDeclaration(varDecl, symbols);
            },
            .FuncDecl => |funDecl| {
                try self.typeCheckFunctionDeclaration(funDecl, sybols);
            }
        }
    }

    pub fn typeCheckVariableDeclaration(self: *SemanticAnalysis, decl: VariableDeclaration, symbols: *SymbolTable) !void {
        try symbols.appendSym(decl.identifier, .{
            .typeT = .Int,
        });
        if (decl.init) |initExprId| {
            try self.typeCheckExprId(initExprId, symbols);
        }
    }

    pub fn typeCheckFunctionDeclaration(self: *SemanticAnalysis, decl: FunctionDeclaration, symbols: *SymbolTable) !void {
        const funType = try self.funType(decl.params.len);
        const hasBody = decl.body != null;
        var alreadyDefined = false;

        if (symbols.getSym(decl.identifier)) |old_symbol| {
            switch (old_symbol.typeT) {
                .Int => return error.IncompatibleFunctionDeclarations,

                .Function => |oldFunction| {
                    if (oldFunction.paramCount != decl.params.len) {
                        return error.IncompatibleFunctionDeclarations;
                    }

                    if (oldFunction.defined and hasBody) {
                        return error.FunctionDefinedMoreThanOnce;
                    }

                    alreadyDefined = oldFunction.defined;
                },
            }
        }

        try symbols.appendSym(decl.identifier, .{
            .typeT = .{
                .Function = .{
                    .paramCount = decl.params.len,
                    .defined = hasBody or alreadyDefined,
                },
            },
        });

        if (hasBody) {
            for (decl.params) |param| {
                if (param.variableType == .Void) continue;
                try symbols.appendSym(decl.identifier, .{
                    .typeT = .Int,
                });
            }
            try typeCheckBlock(decl.body);
        }
    }

    pub fn typeCheckBlock(
        self: *SemanticAnalysis,
        block: Block,
        symbols: *SymbolTable,
    ) !void {
        for (block.items) |item| {
            switch (item) {
                .declaration => |decl| try self.typeCheckDeclaration(decl, symbols),
                .statement => |stmt| try self.typeCheckStatement(stmt, symbols),
            }
        }
    }

    pub fn typeCheckExprId(
        self: *SemanticAnalysis,
        exprId: ExprId,
        symbols: *SymbolTable,
    ) !void {
        const expr = self.transformedAst.getExpr(exprId)
            orelse return error.SemAnalysisMissingExpr;
        try self.typeCheckExpr(expr, symbols);
    }

    pub fn typeCheckExpr(self: *SemanticAnalysis, expr: Expr, symbols: *SymbolTable) !void {
        switch(expr) {
            .FunctionCall => |call| {
                const sym = symbols.getSym(call.identifier)
                    orelse return error.UndeclaredFunctionCall;

                switch (sym.typeT) {
                    .Function => |fun| {
                        const argCount = if (call.args) |args| args.len else 0;

                        if (fun.paramCount != argCount) {
                            return error.FunctionCalledWithWrongNumberOfArgs;
                        }

                        if (call.args) |args| {
                            for (args) |argId| {
                                try self.typeCheckExprId(argId, symbols);
                            }
                        }
                    },
                    .Int => return error.VariableUsedAsFunction,
                }
            },
            .Var => |varExpr| {
                const sym = symbols.getSym(varExpr.identifier)
                    orelse return error.UndeclaredVariable;

                switch (sym.typeT) {
                    .Int => {},
                    .Function => return error.FunctionNameUsedAsVariable,
                }
            },

            .UnaryOp => |unary| {
                try self.typeCheckExprId(unary.expr, symbols);
            },

            .BinaryOp => |binary| {
                try self.typeCheckExprId(binary.left, symbols);
                try self.typeCheckExprId(binary.right, symbols);
            },

            .Assignment => |assignment| {
                try self.typeCheckExprId(
                    assignment.leftExpr,
                    symbols,
                );
                try self.typeCheckExprId(
                    assignment.rightExpr,
                    symbols,
                );
            },

            .Conditional => |conditional| {
                try self.typeCheckExprId(
                    conditional.condition,
                    symbols,
                );
                try self.typeCheckExprId(
                    conditional.leftExpr,
                    symbols,
                );
                try self.typeCheckExprId(
                    conditional.rightExpr,
                    symbols,
                );
            },
            
        }
    }

};
