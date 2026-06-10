const std = @import("std");

const utilities = @import("utilities");
const tokens_mod = @import("./tokens.zig");
const trees = @import("./ast.zig");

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

const ExprId = trees.ExprId;

const OperatorPrecedenceHelper = tokens_mod.OperatorPrecedenceHelper;
const UuidGen = utilities.uuid.UUID;
const Token = tokens_mod.Token;
const TokenType = tokens_mod.TOKENS;

const TempVarRegistry = @import("./temp-registries.zig").TempVarRegistry;

pub const VariableMap = struct {
    allocator: std.mem.Allocator,
    varMap: std.StringHashMap([]const u8) = undefined,

    pub fn init(allocator: std.mem.Allocator) VariableMap {
        return .{
            .allocator = allocator,
            .varMap = .init(allocator),
        };
    }

    pub fn deinit(self: *VariableMap) !void {
        self.varMap.deinit();
    }

    pub fn getVar(self: *VariableMap, identifier: []const u8) ?[]const u8 {
        return self.varMap.get(identifier);
    }

    pub fn appendVar(self: *VariableMap, identifier: []const u8, uniqueName: []const u8) !void {
        try self.varMap.put(identifier, uniqueName);
    }
};

pub const SemanticAnalysis = struct {
    allocator: std.mem.Allocator,
    arena: std.heap.ArenaAllocator,

    ast: Tree,
    transformedBlockItems: std.ArrayList(BlockItem) = .empty,
    transformedAst: Tree,

    varMap: VariableMap = undefined,
    globalTempVarRegistry: TempVarRegistry = undefined,

    pub fn init(parent_allocator: std.mem.Allocator, tree: Tree, tempVarRegistry: TempVarRegistry) SemanticAnalysis {
        _ = parent_allocator;
        var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
        const allocator = arena.allocator();

        return .{
            .arena = arena,
            .allocator = allocator,
            .ast = tree,
            .transformedAst = Tree.init(allocator),
            .transformedBlockItems = .empty,
            .varMap = VariableMap.init(allocator),
            .globalTempVarRegistry = tempVarRegistry,
        };
    }

    pub fn deinit(self: *SemanticAnalysis) !void {
        self.transformedAst.deinit(); // DOUBLE FREE?
        try self.varMap.deinit();
        self.ast.deinit();
        self.arena.deinit();
    }

    pub fn resolve(self: *SemanticAnalysis) !void {
        for (self.ast.rootFun.body) |blockItem| {
            try self.transformedBlockItems.append(self.allocator, try self.resolveBlockItem(blockItem));
        }
        self.transformedAst.rootFun = .{
            .name = self.ast.rootFun.name,
            .body = self.transformedBlockItems.items,
        };
    }

    pub fn resolveBlockItem(self: *SemanticAnalysis, blockItem: BlockItem) anyerror!BlockItem {
        return switch (blockItem) {
            .declaration => |decl| {
                return BlockItem{ .declaration = try self.resolveDeclaration(decl, &self.varMap) };
            },
            .statement => |stmnt| {
                return BlockItem{ .statement = try self.resolveStatement(stmnt, &self.varMap) };
            },
        };
    }

    pub fn resolveDeclaration(self: *SemanticAnalysis, declaration: Declaration, varMap: *VariableMap) anyerror!Declaration {
        if (varMap.getVar(declaration.identifier) != null) {
            return error.DuplicateVariableDeclaration;
        }
        const uniqueName = try self.globalTempVarRegistry.getTempVarNameWithPrefix(self.allocator, declaration.identifier);
        try varMap.appendVar(declaration.identifier, uniqueName);

        const initExpr: ?ExprId = declaration.init;
        if (declaration.init) |initExpressionId| {
            try self.resolveExprId(initExpressionId, varMap);
        }

        return Declaration{ .identifier = uniqueName, .init = initExpr };
    }

    pub fn resolveStatement(self: *SemanticAnalysis, stmnt: Statement, varMap: *VariableMap) anyerror!Statement {
        return switch (stmnt) {
            .Return => |retExpr| {
                return Statement{ .Return = .{ .returnValue = try self.resolveExpr(retExpr, varMap) } };
            },
            .Expression => |expr| {
                return Statement{ .Expression = try self.resolveExpr(expr, varMap) };
            },
            .Null => return Statement.Null,
        };
    }

    // FIXME: maybe just return wrapper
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
                if (varMap.getVar(varExpr.identifier)) |uniqueVarName| {
                    return Expr{ .Var = .{
                        .identifier = uniqueVarName,
                    } };
                } else {
                    return error.UndeclaredVariable;
                }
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
            else => {
                return expr;
            },
        };
    }
};
