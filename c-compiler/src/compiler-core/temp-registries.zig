const std = @import("std");

pub const TempVarRegistry = struct {
    count: i64 = 0,

    pub fn getTempVarName(self: *TempVarRegistry, allocator: std.mem.Allocator) ![]const u8 {
        self.count += 1;
        return std.fmt.allocPrint(allocator, "tmp.{d}", .{self.count});
    }

    pub fn getTempVarNameWithPrefix(self: *TempVarRegistry, allocator: std.mem.Allocator, prefix: []const u8) ![]const u8 {
        self.count += 1;
        return std.fmt.allocPrint(allocator, "{s}.{d}", .{ prefix, self.count });
    }

    pub fn setCounter(self: *TempVarRegistry, c: i64) void {
        self.count = c;
    }

    pub fn resetCounter(self: *TempVarRegistry) void {
        self.count = 0;
    }
};

pub const LabelVarRegistry = struct {
    count: i64 = 0,

    pub fn getLabelVarName(self: *LabelVarRegistry, allocator: std.mem.Allocator) ![]const u8 {
        self.count += 1;
        return std.fmt.allocPrint(allocator, "tmp.{d}", .{self.count});
    }

    pub fn prefixWith(self: *LabelVarRegistry, allocator: std.mem.Allocator, prefix: []const u8, postfix: []const u8) ![]const u8 {
        _ = self;
        return std.fmt.allocPrint(allocator, "{s}.{d}", .{ prefix, postfix });
    }

    pub fn getLabelForEnd(self: *LabelVarRegistry, allocator: std.mem.Allocator) ![]const u8 {
        self.count += 1;
        return std.fmt.allocPrint(allocator, "end_Label_{d}", .{self.count});
    }

    pub fn getLabelForFalse(self: *LabelVarRegistry, allocator: std.mem.Allocator) ![]const u8 {
        self.count += 1;
        return std.fmt.allocPrint(allocator, "false_Label_{d}", .{self.count});
    }

    pub fn getLabelForTrue(self: *LabelVarRegistry, allocator: std.mem.Allocator) ![]const u8 {
        self.count += 1;
        return std.fmt.allocPrint(allocator, "true_Label_{d}", .{self.count});
    }

    pub fn setCounter(self: *LabelVarRegistry, c: i64) void {
        self.count = c;
    }

    pub fn resetCounter(self: *LabelVarRegistry) void {
        self.count = 0;
    }
};
