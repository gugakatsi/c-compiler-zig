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

const VariableType = trees.VariableType;
const ForInit = trees.ForInit;

const StatementId = trees.StatementId;
const ExprId = trees.ExprId;

const OperatorPrecedenceHelper = tokens_mod.OperatorPrecedenceHelper;
const UuidGen = utilities.uuid.UUID;
const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

const TempVarRegistry = @import("./temp-registries.zig").TempVarRegistry;

pub const VarMapEntry = struct { name: []const u8, newName: []const u8 = "newname", fromCurrentScope: bool = false, hasLinkage: bool = false };

pub const VariableMap = struct {
    allocator: std.mem.Allocator,
    varMap: std.StringHashMap(VarMapEntry) = undefined,

    pub fn init(allocator: std.mem.Allocator) VariableMap {
        return .{
            .allocator = allocator,
            .varMap = .init(allocator),
        };
    }

    pub fn clone(self: *VariableMap, fromCurrentBlock: bool) !VariableMap {
        var result = VariableMap.init(self.allocator);

        var it = self.varMap.iterator();
        while (it.next()) |entry| {
            var copied = entry.value_ptr.*;
            copied.fromCurrentBlock = fromCurrentBlock;
            try result.varMap.put(entry.key_ptr.*, copied);
        }

        return result;
    }

    pub fn deinit(self: *VariableMap) !void {
        self.varMap.deinit();
    }

    pub fn getVar(self: *VariableMap, identifier: []const u8) ?VarMapEntry {
        return self.varMap.get(identifier);
    }

    pub fn appendVar(self: *VariableMap, identifier: []const u8, entry: VarMapEntry) !void {
        try self.varMap.put(identifier, entry);
    }
};

pub const SymbolTable = struct {
    allocator: std.mem.Allocator,
    symMap: std.StringHashMap(VarMapEntry) = undefined,

    pub fn deinit(self: *VariableMap) !void {
        self.symMap.deinit();
    }

    pub fn getSym(self: *SymbolTable, identifier: []const u8) ?VarMapEntry {
        return self.symMap.get(identifier);
    }

    pub fn appendSym(self: *SymbolTable, identifier: []const u8, entry: VariableType) !void {
        try self.symMap.put(identifier, entry);
    }
};

pub const SemanticAnalysis = struct {
    allocator: std.mem.Allocator,
    arena: *std.heap.ArenaAllocator,

    ast: Tree,
    transformedBlockItems: std.ArrayList(BlockItem) = .empty,
    transformedAst: Tree = undefined,

    identifierMap: VariableMap = undefined,
    globalTempVarRegistry: *TempVarRegistry = undefined,

    pub fn init(arenaAllocator: *std.heap.ArenaAllocator, tree: Tree, tempVarRegistry: *TempVarRegistry) SemanticAnalysis {
        return .{ .arena = arenaAllocator, .allocator = arenaAllocator.allocator(), .ast = tree, .transformedBlockItems = .empty, .globalTempVarRegistry = tempVarRegistry, .varMap = VariableMap.init(arenaAllocator.allocator()), .transformedAst = Tree.init(arenaAllocator.allocator()) };
    }

    pub fn deinit(self: *SemanticAnalysis) !void {
        self.ast.deinit();
        self.transformedAst.deinit(); // DOUBLE FREE?
        try self.varMap.deinit();
        // self.arena.deinit();
    }

    pub fn resolve(self: *SemanticAnalysis) !void {
        for (self.ast.funs) |fun| {
            var newVarMap = try self.varMap.clone(false);
            defer newVarMap.deinit() catch unreachable;
            const funcDecl = try self.resolveFunctionDeclaration(fun, &newVarMap);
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

    pub fn resolveBlockItem(self: *SemanticAnalysis, blockItem: BlockItem, varMap: *VariableMap) anyerror!BlockItem {
        return switch (blockItem) {
            .declaration => |decl| {
                return BlockItem{ .declaration = try self.resolveDeclaration(decl, varMap) };
            },
            .statement => |stmnt| {
                return BlockItem{ .statement = try self.resolveStatement(stmnt, varMap) };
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

    pub fn resolveDeclaration(self: *SemanticAnalysis, decl: Declaration, varMap: *VariableMap) anyerror!Declaration {
        switch(decl) {
            .VarDecl => |declaration| {
                if (varMap.getVar(declaration.identifier)) |entry| {
                    if (entry.fromCurrentBlock) {
                        return error.DuplicateVariableDeclaration;
                    }
                }
                const uniqueName = try self.globalTempVarRegistry.getTempVarNameWithPrefix(self.allocator, declaration.identifier);
                try varMap.appendVar(declaration.identifier, .{ .name = uniqueName, .fromCurrentBlock = true });

                const initExpr: ?ExprId = declaration.init;
                if (declaration.init) |initExpressionId| {
                    try self.resolveExprId(initExpressionId, varMap);
                }

                return .{ 
                    .VarDecl = .{
                        .identifier = uniqueName, 
                        .init = initExpr 
                    }
                };
            },
            .FuncDecl => |funcDeclr| {
                const funcDeclr = try self.resolveFunctionDeclaration();
                return .{
                    .FuncDecl = funcDeclr
                }
            }
        }
    }

    pub fn resolveStatement(self: *SemanticAnalysis, stmnt: Statement, varMap: *VariableMap) anyerror!Statement {
        return switch (stmnt) {
            .Return => |retExpr| {
                return Statement{ .Return = .{ .returnValue = try self.resolveExpr(retExpr.returnValue, varMap) } };
            },
            .Expression => |expr| {
                return Statement{ .Expression = try self.resolveExpr(expr, varMap) };
            },
            .If => |ifStmnt| {
                try self.resolveExprId(ifStmnt.cond, varMap);
                try self.resolveStatementId(ifStmnt.thenStatement, varMap);
                if (ifStmnt.elseStatement) |elseStatementId| {
                    try self.resolveStatementId(elseStatementId, varMap);
                }
                return Statement{ .If = .{ .cond = ifStmnt.cond, .thenStatement = ifStmnt.thenStatement, .elseStatement = ifStmnt.elseStatement } };
            },
            // Loops
            .While => |whileStmnt| {
                try self.resolveExprId(whileStmnt.condition, varMap);
                try self.resolveStatementId(whileStmnt.body, varMap);
                return .{ .While = .{ .labelIdentifier = whileStmnt.labelIdentifier, .condition = whileStmnt.condition, .body = whileStmnt.body } };
            },
            .DoWhile => |doWhile| {
                try self.resolveExprId(doWhile.condition, varMap);
                try self.resolveStatementId(doWhile.body, varMap);
                return .{ .DoWhile = .{ .labelIdentifier = doWhile.labelIdentifier, .condition = doWhile.condition, .body = doWhile.body } };
            },
            .For => |forStmnt| {
                var newVarMap = try varMap.clone(false);
                defer newVarMap.deinit() catch unreachable;
                const initStmnt = try self.resolveForInit(forStmnt.init, &newVarMap);
                try self.resolveOptionalExpr(forStmnt.condition, &newVarMap);
                try self.resolveOptionalExpr(forStmnt.exp, &newVarMap);
                try self.resolveStatementId(forStmnt.body, &newVarMap);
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
                var newVarMap = try varMap.clone(false);
                defer newVarMap.deinit() catch unreachable;
                try self.resolveBlockId(compound.block, &newVarMap);
                return .{ .Compound = .{ .block = compound.block } };
            },
        };
    }

    pub fn resolveFunctionDeclaration(self* SemanticAnalysis, decl: FunctionDeclaration, identifierMap: *VariableMap) anyerror!FunctionDeclaration {
        if (identifierMap.getVar(decl.identifier) != null) {
            const prevEntry = identifierMap.getVar(decl.identifier) orelse return error.NoEntryFuncDeclaration;
            if (prevEntry.fromCurrentScope and !prevEntry.hasLinkage) {
                return error.DuplicateDeclaration;
            }
        }

        // Add new name to map
        try identifierMap.appendVar(decl.identifier, .{
            .fromCurrentScope = true,
            .hasLinkage = true
        });

        // Copy map and resolve params
        const innerMap = try varMap.clone(false);
        const newParams = try self.resolveParams(decl.params, &innerMap);

        // resolveBlock bodies
        if (decl.body) |declBody| {
            const newBody = try self.resolveBlock(decl.body, &innerMap);
            return .{
                .identifier = decl.identifier,
                .params = newParams,
                .body = newBody
            }
        }

        // return
        return .{
            .identifier = decl.identifier,
            .params = newParams,
            .body = null
        }
    }

    pub fn resolveLocalFunctionDeclaration(self: *SemanticAnalysis, decl: FunctionDeclaration, identifierMap: *VariableMap) anyerror!FunctionDeclaration {
        // . To process a local function declaration, first
        /// check if it has a body. If it does, throw an error; otherwise, call resolve
        // _function_declaration, which we defined in Listing 9-19.
        if (decl.body) |body| {
            _ = body;
            return error.ErrorLocalFuncDeclarationWithBody;
        }

        return try self.resolveFunctionDeclaration(decl, identifierMap);
    }

    pub fn resolveParams(self: *SemanticAnalysis, params: []FunctionParam, identifierMap: *VariableMap) []FunctionParam {
        // 1. no duplicates
        // 2. generate unique name for it
        // 3. 
        for (params) |param| {
            if (param.variableType == .Void) continue;
            if (varMap.getVar(param.identifier)) |entry| {
                if (entry.fromCurrentBlock) {
                    return error.DuplicateVariableDeclaration;
                }
            } else {
                const uniqueName = try self.globalTempVarRegistry.getTempVarNameWithPrefix(self.allocator, param.identifier);
                try identifierMap.appendVar(param.identifier, .{ .name = uniqueName, .fromCurrentScope = true });
            }
        }
    }

    pub fn resolveForInit(self: *SemanticAnalysis, initStmnt: ForInit, varMap: *VariableMap) anyerror!ForInit {
        switch (initStmnt) {
            .InitExpr => |initExpr| {
                try self.resolveOptionalExpr(initExpr.expr, varMap);
                return ForInit{ .InitExpr = .{ .expr = initExpr.expr } };
            },
            .Declaration => |initDeclr| {
                const declr = try self.resolveDeclaration(initDeclr.decl, varMap);
                return ForInit{ .Declaration = .{ .decl = declr } };
            },
        }
    }

    pub fn resolveOptionalExpr(self: *SemanticAnalysis, exprId: ?ExprId, varMap: *VariableMap) !void {
        if (exprId) |id| {
            try self.resolveExprId(id, varMap);
        }
    }

    pub fn resolveBlockId(self: *SemanticAnalysis, blockId: BlockId, varMap: *VariableMap) !void {
        const block = self.ast.getBlock(blockId) orelse return error.SemAnalysisMissingBlock;
        const resolved = try self.resolveBlock(block, varMap);
        try self.transformedAst.blockStorage.put(blockId, resolved);
    }

    pub fn resolveBlock(self: *SemanticAnalysis, block: Block, varMap: *VariableMap) anyerror!Block {
        var items: std.ArrayList(BlockItem) = .empty;
        for (block.items) |blockItem| {
            try items.append(self.allocator, try self.resolveBlockItem(blockItem, varMap));
        }
        return Block{ .items = try items.toOwnedSlice(self.allocator) };
    }

    // FIXME: maybe just return wrapper
    pub fn resolveStatementId(self: *SemanticAnalysis, statementId: StatementId, varMap: *VariableMap) !void {
        const stmnt = self.ast.getStmnt(statementId) orelse return error.SemAnalysisMissingStmnt;
        const resolved = try self.resolveStatement(stmnt, varMap);
        try self.transformedAst.stmntStorage.put(statementId, resolved);
    }

    pub fn resolveExprId(self: *SemanticAnalysis, exprId: ExprId, varMap: *VariableMap) !void {
        const expr = self.ast.getExpr(exprId) orelse return error.SemAnalysisMissingExpr;
        const resolved = try self.resolveExpr(expr, varMap);
        try self.transformedAst.exprStorage.put(exprId, resolved);
    }

    pub fn retrieveExprAndResolve(self: *SemanticAnalysis, exprId: ExprId, varMap: *VariableMap) anyerror!Expr {
        const expr = self.ast.getExpr(exprId) orelse return error.SemAnalysisMissingExpr;
        const resolved = try self.resolveExpr(expr, varMap);
        return resolved;
    }

    pub fn resolveExpr(self: *SemanticAnalysis, expr: Expr, varMap: *VariableMap) anyerror!Expr {
        return switch (expr) {
            .Assignment => |assignment| {
                const left = try self.retrieveExprAndResolve(assignment.leftExpr, varMap);
                switch (left) {
                    .Var => {},
                    else => return error.InvalidLvalue,
                }

                try self.resolveExprId(assignment.leftExpr, varMap);
                try self.resolveExprId(assignment.rightExpr, varMap);

                return Expr{
                    .Assignment = .{
                        .leftExpr = assignment.leftExpr,
                        .rightExpr = assignment.rightExpr,
                    },
                };
            },
            .Var => |varExpr| {
                const entry = varMap.getVar(varExpr.identifier) orelse return error.UndeclaredVariable;
                return .{ .Var = .{ .identifier = entry.name } };
            },
            .BinaryOp => |bin| {
                try self.resolveExprId(bin.left, varMap);
                try self.resolveExprId(bin.right, varMap);
                return expr;
            },
            .UnaryOp => |un| {
                try self.resolveExprId(un.expr, varMap);
                return expr;
            },
            .Conditional => |condtnl| {
                try self.resolveExprId(condtnl.condition, varMap);
                try self.resolveExprId(condtnl.leftExpr, varMap);
                try self.resolveExprId(condtnl.rightExpr, varMap);
                return expr;
            },
            .FunctionCall => |funcCall| {
                if (varMap.getVar(funcCall.identifier) != null) {
                    const newFunName = varMap.getVar(funcCall.identifier).newName orelse return error.NoNewNameForFunctionCall;

                    if (funcCall.args) |args| {
                        for (args) |argExpId| {
                            try self.resolveExprId(argExpId);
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
    pub fn typeCheckDeclaration(self: *SemanticAnalysis, decl: VariableDeclaration, symbols: *SymbolTable) !void {
        switch(decl) {
            .VarDecl => |varDecl| {
                try self.typeCheckVariableDeclaration(varDecl);
            },
            .FuncDecl => |funDecl| {
                try self.typeCheckFunctionDeclaration(funDecl);
            }
        }
    }

    pub fn typeCheckVariableDeclaration(self: *SemanticAnalysis, decl: VariableDeclaration, symbols: *SymbolTable) !void {
        symbols.appendSym(decl.identifier, .Int);
        if (decl.init) |initExprId| {
            try self.typeCheckExprId(initExprId);
        }
    }

    pub fn typeCheckFunctionDeclaration(self: *SemanticAnalysis, decl: FunctionDeclaration, symbols: *SymbolTable) !void {
        const funType = try self.funType(decl.params.length);
        const hasBody = decl.body != null;
        var alreadyDefined = false;

        if (symbols.getSym(decl.identifier) != null) {
            const oldDecl = symbols.get(decl.identifier) orelse return error.NoSymForFuncDeclr;
            if (oldDecl.typeT != funType) {
                return error.IncompatibleFunctionDeclarations;
            }
            alreadyDefined = true;
            if (alreadyDefined and hasBody) {
                return error.FunctionDefinedMoreThanOnce;
            }
        }

        symbols.appendSym(decl.identifier, funType); //missing defined field

        if (hasBody) {
            for (decl.params) |param| {
                symbols.appendSym(param.identifier, .Int);
            }
            try typeCheckBlock(decl.body);
        }
    }

    pub fn typeCheckBlock(self: *SemanticAnalysis, block: Block, symbols: *SymbolTable) !void {

    }

    pub fn typeCheckExprId(self: *SemanticAnalysis, expr: Expr, symbols: *SymbolTable) !void {
        const expr = self.ast.getExpr(exprId) orelse return error.SemAnalysisMissingExpr;
        try self.typeCheckExpr(expr, symbols);
    }

    pub fn typeCheckExpr(self: *SemanticAnalysis, expr: Expr, symbols: *SymbolTable) !void {
        switch(expr) {
            .FunctionCall => |funDecl| {
                fType = symbols.getSym(funDecl.identifier) orelse return error.SemNoFunDeclForIdentifier;
                if (fType == .Int) {

                } else if (fType.paramCount != funDecl.args.length) {

                } 
                for (funDecls.args) |arg| {
                    try selftypeCheckExprId(arg, symbols);
                }
            },
            .Var => |varExpr| {
                if (self.symbols.get(varExpr.identifier).? != .Int) {
                    return error.FunctionNameUsedAsVariable;
                }
            },
        }
    }

};
