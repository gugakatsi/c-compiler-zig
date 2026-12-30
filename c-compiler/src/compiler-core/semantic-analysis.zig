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
        // defined: bool = false,
    },
};

pub const InitialValue = union(enum) {
    Tentative,
    Initial: i64,
    NoInitializer,
};

pub const FunAttr = struct { defined: bool = false, global: bool = false };

pub const StaticAttr = struct {
    initialValue: InitialValue,
    global: bool = false,
};

pub const SymbolAttrs = union(enum) { FunAttr: FunAttr, StaticAttr: StaticAttr, LocalAttr };

pub const SymbolEntry = struct { typeT: Type, attr: SymbolAttrs };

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

    pub fn deinit(self: *SymbolTable) !void {
        self.symMap.deinit();
    }

    pub fn getSym(self: *SymbolTable, identifier: []const u8) ?SymbolEntry {
        return self.symMap.get(identifier);
    }

    pub fn appendSym(self: *SymbolTable, identifier: []const u8, entry: SymbolEntry) !void {
        try self.symMap.put(identifier, entry);
    }
};

// HELPER
// const tag = std.meta.activeTag(data);

// if (tag == .int) {
//     // Handle integer logic
// }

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
        return .{ .arena = arenaAllocator, .allocator = arenaAllocator.allocator(), .ast = tree, .transformedBlockItems = .empty, .globalTempVarRegistry = tempVarRegistry, .identifierMap = IdentifierMap.init(arenaAllocator.allocator()), .transformedAst = Tree.init(arenaAllocator.allocator()), .symTable = SymbolTable.init(arenaAllocator.allocator()) };
    }

    pub fn deinit(self: *SemanticAnalysis) !void {
        self.transformedAst.deinit();
        try self.identifierMap.deinit();
        try self.symTable.deinit();
    }

    pub fn resolve(self: *SemanticAnalysis) !void {
        for (self.ast.declarations.items) |decl| {
            const resolved =
                try self.resolveFileScopeVarDeclaration(
                    decl,
                    &self.identifierMap,
                );

            try self.transformedAst.appendDeclaration(resolved);
        }
    }

    pub fn resolveFileScopeVarDeclaration(self: *SemanticAnalysis, declaration: Declaration, identifierMap: *IdentifierMap) !Declaration {
        switch (declaration) {
            .VarDecl => |decl| {
                try identifierMap.appendVar(decl.identifier, .{
                    .name = decl.identifier,
                    .newName = decl.identifier,
                    .fromCurrentScope = true,
                    .hasLinkage = true,
                });

                if (decl.init) |id| {
                    try self.resolveExprId(id, identifierMap);
                }

                return .{ .VarDecl = decl };
            },
            .FuncDecl => |decl| {
                const resolvedFun = try self.resolveFunctionDeclaration(decl, identifierMap);
                return .{ .FuncDecl = resolvedFun };
            },
        }
    }

    pub fn resolveStatementLabels(self: *SemanticAnalysis) !void {
        for (self.transformedAst.declarations.items) |*declaration| {
            switch (declaration.*) {
                .FuncDecl => |*function| {
                    if (function.body) |*body| {
                        for (body.items) |*item| {
                            switch (item.*) {
                                .statement => |statement| {
                                    item.* = .{
                                        .statement = try self.labelStatement(
                                            statement,
                                            null,
                                        ),
                                    };
                                },
                                .declaration => {},
                            }
                        }
                    }
                },
                .VarDecl => {},
            }
        }
    }

    pub fn resolveBlockItem(self: *SemanticAnalysis, blockItem: BlockItem, identifierMap: *IdentifierMap) anyerror!BlockItem {
        return switch (blockItem) {
            .declaration => |decl| {
                return BlockItem{ .declaration = try self.resolveDeclaration(decl, identifierMap) };
            },
            .statement => |stmnt| {
                return BlockItem{ .statement = try self.resolveStatement(stmnt, identifierMap) };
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

    pub fn resolveDeclaration(self: *SemanticAnalysis, decl: Declaration, identifierMap: *IdentifierMap) anyerror!Declaration {
        switch (decl) {
            .VarDecl => |declaration| {
                if (identifierMap.getVar(declaration.identifier)) |oldEntry| {
                    if (oldEntry.fromCurrentScope) {
                        if (declaration.storageClass == .EXTERN) {
                            if (!oldEntry.hasLinkage) {
                                return error.ConflictingLocalDeclarations;
                            }
                        } else {
                            return error.DuplicateVariableDeclaration;
                        }
                    }
                }

                if (declaration.storageClass == .EXTERN) {
                    try identifierMap.appendVar(declaration.identifier, .{ .name = declaration.identifier, .newName = declaration.identifier, .fromCurrentScope = true, .hasLinkage = true });
                    return .{ .VarDecl = declaration };
                }

                const uniqueName = try self.globalTempVarRegistry.getTempVarNameWithPrefix(self.allocator, declaration.identifier);
                try identifierMap.appendVar(
                    declaration.identifier,
                    .{
                        .name = uniqueName,
                        .newName = uniqueName,
                        .fromCurrentScope = true,
                        .hasLinkage = false,
                    },
                );

                const initExpr: ?ExprId = declaration.init;
                if (declaration.init) |initExpressionId| {
                    try self.resolveExprId(initExpressionId, identifierMap);
                }

                return .{ .VarDecl = .{ .identifier = uniqueName, .init = initExpr, .storageClass = declaration.storageClass } };
            },
            .FuncDecl => |funcDeclr| {
                const resolved = try self.resolveLocalFunctionDeclaration(funcDeclr, identifierMap);
                return .{ .FuncDecl = resolved };
            },
        }
    }

    pub fn resolveStatement(self: *SemanticAnalysis, stmnt: Statement, identifierMap: *IdentifierMap) anyerror!Statement {
        return switch (stmnt) {
            .Return => |retExpr| {
                return Statement{ .Return = .{ .returnValue = try self.resolveExpr(retExpr.returnValue, identifierMap) } };
            },
            .Expression => |expr| {
                return Statement{ .Expression = try self.resolveExpr(expr, identifierMap) };
            },
            .If => |ifStmnt| {
                try self.resolveExprId(ifStmnt.cond, identifierMap);
                try self.resolveStatementId(ifStmnt.thenStatement, identifierMap);
                if (ifStmnt.elseStatement) |elseStatementId| {
                    try self.resolveStatementId(elseStatementId, identifierMap);
                }
                return Statement{ .If = .{ .cond = ifStmnt.cond, .thenStatement = ifStmnt.thenStatement, .elseStatement = ifStmnt.elseStatement } };
            },
            // Loops
            .While => |whileStmnt| {
                try self.resolveExprId(whileStmnt.condition, identifierMap);
                try self.resolveStatementId(whileStmnt.body, identifierMap);
                return .{ .While = .{ .labelIdentifier = whileStmnt.labelIdentifier, .condition = whileStmnt.condition, .body = whileStmnt.body } };
            },
            .DoWhile => |doWhile| {
                try self.resolveExprId(doWhile.condition, identifierMap);
                try self.resolveStatementId(doWhile.body, identifierMap);
                return .{ .DoWhile = .{ .labelIdentifier = doWhile.labelIdentifier, .condition = doWhile.condition, .body = doWhile.body } };
            },
            .For => |forStmnt| {
                var newIdentifierMap = try identifierMap.clone(false);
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
                var newIdentifierMap = try identifierMap.clone(false);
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
        try identifierMap.appendVar(decl.identifier, .{ .name = decl.identifier, .newName = decl.identifier, .fromCurrentScope = true, .hasLinkage = true });

        // Copy map and resolve params
        var innerMap = try identifierMap.clone(false);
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
                .storageClass = decl.storageClass,
            };
        }

        // return
        return .{ .identifier = decl.identifier, .params = newParams, .body = null, .storageClass = decl.storageClass };
    }

    pub fn resolveLocalFunctionDeclaration(self: *SemanticAnalysis, decl: FunctionDeclaration, identifierMap: *IdentifierMap) anyerror!FunctionDeclaration {
        // . To process a local function declaration, first
        // check if it has a body. If it does, throw an error; otherwise, call resolve
        // _function_declaration, which we defined in Listing 9-19.
        if (decl.storageClass == .STATIC) {
            return error.StaticFunctionDeclarationInBlockScope;
        }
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

    pub fn resolveForInit(self: *SemanticAnalysis, initStmnt: ForInit, identifierMap: *IdentifierMap) anyerror!ForInit {
        switch (initStmnt) {
            .InitExpr => |initExpr| {
                try self.resolveOptionalExpr(initExpr.expr, identifierMap);
                return ForInit{ .InitExpr = .{ .expr = initExpr.expr } };
            },
            .Declaration => |initDeclr| {
                const declr = try self.resolveDeclaration(.{ .VarDecl = initDeclr.decl }, identifierMap);
                return ForInit{ .Declaration = .{ .decl = declr.VarDecl } }; // ADD aditional err check?
            },
        }
    }

    pub fn resolveOptionalExpr(self: *SemanticAnalysis, exprId: ?ExprId, identifierMap: *IdentifierMap) !void {
        if (exprId) |id| {
            try self.resolveExprId(id, identifierMap);
        }
    }

    pub fn resolveBlockId(self: *SemanticAnalysis, blockId: BlockId, identifierMap: *IdentifierMap) !void {
        const block = self.ast.getBlock(blockId) orelse return error.SemAnalysisMissingBlock;
        const resolved = try self.resolveBlock(block, identifierMap);
        try self.transformedAst.blockStorage.put(blockId, resolved);
    }

    pub fn resolveBlock(self: *SemanticAnalysis, block: Block, identifierMap: *IdentifierMap) anyerror!Block {
        var items: std.ArrayList(BlockItem) = .empty;
        for (block.items) |blockItem| {
            try items.append(self.allocator, try self.resolveBlockItem(blockItem, identifierMap));
        }
        return Block{ .items = try items.toOwnedSlice(self.allocator) };
    }

    // FIXME: maybe just return wrapper
    pub fn resolveStatementId(self: *SemanticAnalysis, statementId: StatementId, identifierMap: *IdentifierMap) !void {
        const stmnt = self.ast.getStmnt(statementId) orelse return error.SemAnalysisMissingStmnt;
        const resolved = try self.resolveStatement(stmnt, identifierMap);
        try self.transformedAst.stmntStorage.put(statementId, resolved);
    }

    pub fn resolveExprId(self: *SemanticAnalysis, exprId: ExprId, identifierMap: *IdentifierMap) !void {
        const expr = self.ast.getExpr(exprId) orelse return error.SemAnalysisMissingExpr;
        const resolved = try self.resolveExpr(expr, identifierMap);
        try self.transformedAst.exprStorage.put(exprId, resolved);
    }

    pub fn retrieveExprAndResolve(self: *SemanticAnalysis, exprId: ExprId, identifierMap: *IdentifierMap) anyerror!Expr {
        const expr = self.ast.getExpr(exprId) orelse return error.SemAnalysisMissingExpr;
        const resolved = try self.resolveExpr(expr, identifierMap);
        return resolved;
    }

    pub fn resolveExpr(self: *SemanticAnalysis, expr: Expr, identifierMap: *IdentifierMap) anyerror!Expr {
        return switch (expr) {
            .Assignment => |assignment| {
                const left = try self.retrieveExprAndResolve(assignment.leftExpr, identifierMap);
                switch (left) {
                    .Var => {},
                    else => return error.InvalidLvalue,
                }

                try self.resolveExprId(assignment.leftExpr, identifierMap);
                try self.resolveExprId(assignment.rightExpr, identifierMap);

                return Expr{
                    .Assignment = .{
                        .leftExpr = assignment.leftExpr,
                        .rightExpr = assignment.rightExpr,
                    },
                };
            },
            .Var => |varExpr| {
                const entry = identifierMap.getVar(varExpr.identifier) orelse return error.UndeclaredVariable;
                return .{ .Var = .{ .identifier = entry.name } };
            },
            .BinaryOp => |bin| {
                try self.resolveExprId(bin.left, identifierMap);
                try self.resolveExprId(bin.right, identifierMap);
                return expr;
            },
            .UnaryOp => |un| {
                try self.resolveExprId(un.expr, identifierMap);
                return expr;
            },
            .Conditional => |condtnl| {
                try self.resolveExprId(condtnl.condition, identifierMap);
                try self.resolveExprId(condtnl.leftExpr, identifierMap);
                try self.resolveExprId(condtnl.rightExpr, identifierMap);
                return expr;
            },
            .FunctionCall => |funcCall| {
                if (identifierMap.getVar(funcCall.identifier) != null) {
                    const identifier = identifierMap.getVar(funcCall.identifier) orelse return error.NoNewNameForFunctionCall;
                    const newName = identifier.newName;

                    if (funcCall.args) |args| {
                        for (args) |argExpId| {
                            try self.resolveExprId(argExpId, identifierMap);
                        }
                    }

                    // FIXME
                    return .{ .FunctionCall = .{
                        .identifier = newName,
                        .args = if (funcCall.args) |args|
                            try self.allocator.dupe(ExprId, args)
                        else
                            null,
                    } };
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
    pub fn typeCheck(self: *SemanticAnalysis) !void {
        for (self.transformedAst.declarations.items) |declaration| {
            switch (declaration) {
                .VarDecl => |variable| {
                    try self.typeCheckFileScopeVariableDeclaration(
                        variable,
                        &self.symTable,
                    );
                },

                .FuncDecl => |function| {
                    try self.typeCheckFunctionDeclaration(
                        function,
                        &self.symTable,
                    );
                },
            }
        }
    }

    pub fn typeCheckDeclaration(self: *SemanticAnalysis, decl: Declaration, symbols: *SymbolTable) !void {
        switch (decl) {
            .VarDecl => |varDecl| {
                try self.typeCheckLocalVarDeclaration(varDecl, symbols); // FIXME not sure
            },
            .FuncDecl => |funDecl| {
                try self.typeCheckFunctionDeclaration(funDecl, symbols);
            },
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

    pub fn typeCheckFunctionDeclaration(
        self: *SemanticAnalysis,
        decl: FunctionDeclaration,
        symbols: *SymbolTable,
    ) anyerror!void {
        const hasBody = decl.body != null;
        var alreadyDefined = false;
        var global = decl.storageClass != .STATIC;

        if (symbols.getSym(decl.identifier)) |oldSymbol| {
            switch (oldSymbol.typeT) {
                .Int => return error.IncompatibleFunctionDeclarations,

                .Function => |oldFunction| {
                    if (oldFunction.paramCount != decl.params.len) {
                        return error.IncompatibleFunctionDeclarations;
                    }

                    const oldAttrs = switch (oldSymbol.attr) {
                        .FunAttr => |attrs| attrs,
                        else => return error.InvalidFunctionAttributes,
                    };

                    if (oldAttrs.defined and hasBody) {
                        return error.FunctionDefinedMoreThanOnce;
                    }

                    if (oldAttrs.global and decl.storageClass == .STATIC) {
                        return error.StaticFunctionFollowsNonStatic;
                    }

                    alreadyDefined = oldAttrs.defined;
                    global = oldAttrs.global;
                },
            }
        }

        try symbols.appendSym(decl.identifier, .{
            .typeT = .{
                .Function = .{
                    .paramCount = decl.params.len,
                },
            },
            .attr = .{
                .FunAttr = .{
                    .defined = alreadyDefined or hasBody,
                    .global = global,
                },
            },
        });

        if (decl.body) |body| {
            for (decl.params) |param| {
                if (param.variableType == .Void) continue;

                try symbols.appendSym(param.identifier, .{
                    .typeT = .Int,
                    .attr = .LocalAttr,
                });
            }

            try self.typeCheckBlock(body, symbols);
        }
    }

    pub fn typeCheckFileScopeVariableDeclaration(
        self: *SemanticAnalysis,
        varDecl: VariableDeclaration,
        symbols: *SymbolTable,
    ) !void {
        var initialValue: InitialValue =
            if (varDecl.init) |initializer_id| blk: {
                const initializer =
                    self.transformedAst.getExpr(initializer_id) orelse
                    return error.SemAnalysisMissingExpr;

                break :blk switch (initializer) {
                    .Int => |value| .{ .Initial = value },
                    else => return error.NonConstantInitializer,
                };
            } else if (varDecl.storageClass == .EXTERN)
                .NoInitializer
            else
                .Tentative;

        var global = varDecl.storageClass != .STATIC;

        if (symbols.getSym(varDecl.identifier)) |oldSymbol| {
            switch (oldSymbol.typeT) {
                .Int => {},
                .Function => return error.FuncRedeclaredAsVariable,
            }

            const oldAttrs = switch (oldSymbol.attr) {
                .StaticAttr => |attrs| attrs,
                else => return error.InvalidVariableAttributes,
            };

            if (varDecl.storageClass == .EXTERN) {
                global = oldAttrs.global;
            } else if (oldAttrs.global != global) {
                return error.SemAnalysisErrorConflictingVariableLinkage;
            }

            initialValue = switch (oldAttrs.initialValue) {
                .Initial => switch (initialValue) {
                    .Initial => return error.ConflictingFileScopeDefinitions,
                    else => oldAttrs.initialValue,
                },

                .Tentative => switch (initialValue) {
                    .Initial => initialValue,
                    else => .Tentative,
                },

                .NoInitializer => initialValue,
            };
        }

        try symbols.appendSym(varDecl.identifier, .{
            .typeT = .Int,
            .attr = .{
                .StaticAttr = .{
                    .initialValue = initialValue,
                    .global = global,
                },
            },
        });
    }

    pub fn typeCheckLocalVarDeclaration(
        self: *SemanticAnalysis,
        decl: VariableDeclaration,
        symbols: *SymbolTable,
    ) anyerror!void {
        if (decl.storageClass == .EXTERN) {
            // A block-scope extern declaration cannot have an initializer.
            if (decl.init != null) {
                return error.InitializerOnLocalExternVarDeclaration;
            }

            if (symbols.getSym(decl.identifier)) |entry| {
                switch (entry.typeT) {
                    .Int => {},
                    .Function => return error.FunctionRedeclaredAsVariable,
                }
            } else {
                // The definition may appear in another translation unit.
                try symbols.appendSym(decl.identifier, .{
                    .typeT = .Int,
                    .attr = .{
                        .StaticAttr = .{
                            .initialValue = .NoInitializer,
                            .global = true,
                        },
                    },
                });
            }
        } else if (decl.storageClass == .STATIC) {
            // Static locals default to zero and require a constant initializer.
            const initialValue: InitialValue =
                if (decl.init) |initializer_id| blk: {
                    const initializer =
                        self.transformedAst.getExpr(initializer_id) orelse
                        return error.SemAnalysisMissingExpr;

                    break :blk switch (initializer) {
                        .Int => |value| .{ .Initial = value },
                        else => return error.NonConstantInitializerOnLocalVariable,
                    };
                } else .{
                    .Initial = 0,
                };

            try symbols.appendSym(decl.identifier, .{
                .typeT = .Int,
                .attr = .{
                    .StaticAttr = .{
                        .initialValue = initialValue,
                        .global = false,
                    },
                },
            });
        } else {
            // Ordinary local variable: it lives in the function's stack frame.
            try symbols.appendSym(decl.identifier, .{
                .typeT = .Int,
                .attr = .LocalAttr,
            });

            if (decl.init) |initializer_id| {
                try self.typeCheckExprId(initializer_id, symbols);
            }
        }
    }

    pub fn typeCheckBlock(
        self: *SemanticAnalysis,
        block: Block,
        symbols: *SymbolTable,
    ) anyerror!void {
        for (block.items) |item| {
            switch (item) {
                .declaration => |decl| try self.typeCheckDeclaration(decl, symbols),
                .statement => |stmt| try self.typeCheckStatement(stmt, symbols),
            }
        }
    }

    pub fn typeCheckStatement(
        self: *SemanticAnalysis,
        statement: Statement,
        symbols: *SymbolTable,
    ) anyerror!void {
        switch (statement) {
            .Return => |ret| {
                try self.typeCheckExpr(
                    ret.returnValue,
                    symbols,
                );
            },

            .Expression => |expression| {
                try self.typeCheckExpr(expression, symbols);
            },

            .If => |ifStatement| {
                try self.typeCheckExprId(
                    ifStatement.cond,
                    symbols,
                );
                try self.typeCheckStatementId(
                    ifStatement.thenStatement,
                    symbols,
                );

                if (ifStatement.elseStatement) |elseId| {
                    try self.typeCheckStatementId(
                        elseId,
                        symbols,
                    );
                }
            },

            .While => |loop| {
                try self.typeCheckExprId(
                    loop.condition,
                    symbols,
                );
                try self.typeCheckStatementId(
                    loop.body,
                    symbols,
                );
            },

            .DoWhile => |loop| {
                try self.typeCheckExprId(
                    loop.condition,
                    symbols,
                );
                try self.typeCheckStatementId(
                    loop.body,
                    symbols,
                );
            },

            .For => |loop| {
                switch (loop.init) {
                    .InitExpr => |initExpr| {
                        if (initExpr.expr) |expressionId| {
                            try self.typeCheckExprId(
                                expressionId,
                                symbols,
                            );
                        }
                    },

                    .Declaration => |declaration| {
                        if (declaration.decl.storageClass != null)
                            return error.StorageClassInForInit;

                        try self.typeCheckLocalVarDeclaration(
                            declaration.decl,
                            symbols,
                        );
                    },
                }

                if (loop.condition) |conditionId| {
                    try self.typeCheckExprId(
                        conditionId,
                        symbols,
                    );
                }

                if (loop.exp) |postId| {
                    try self.typeCheckExprId(
                        postId,
                        symbols,
                    );
                }

                try self.typeCheckStatementId(
                    loop.body,
                    symbols,
                );
            },

            .Compound => |compound| {
                const block =
                    self.transformedAst.getBlock(compound.block) orelse
                    return error.SemAnalysisMissingBlock;

                try self.typeCheckBlock(block, symbols);
            },

            .Break, .Continue, .Null => {},
        }
    }

    pub fn typeCheckStatementId(self: *SemanticAnalysis, statementId: StatementId, symbols: *SymbolTable) anyerror!void {
        const stmnt = self.transformedAst.getStmnt(statementId) orelse return error.SemAnalysisMissingStatemnt;
        try self.typeCheckStatement(stmnt, symbols);
    }

    pub fn typeCheckExprId(
        self: *SemanticAnalysis,
        exprId: ExprId,
        symbols: *SymbolTable,
    ) anyerror!void {
        const expr = self.transformedAst.getExpr(exprId) orelse return error.SemAnalysisMissingExpr;
        try self.typeCheckExpr(expr, symbols);
    }

    pub fn typeCheckExpr(self: *SemanticAnalysis, expr: Expr, symbols: *SymbolTable) !void {
        switch (expr) {
            .Int => {},
            .FunctionCall => |call| {
                const sym = symbols.getSym(call.identifier) orelse return error.UndeclaredFunctionCall;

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
                const sym = symbols.getSym(varExpr.identifier) orelse return error.UndeclaredVariable;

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
