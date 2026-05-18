const std = @import("std");

// Checks dir as well
pub fn ifFileExists(path: []const u8) !bool {
    var flag1 = true;
    std.fs.cwd().access(path, .{}) catch |err| {
        flag1 = if (err == error.FileNotFound) false else true;
    };
    return flag1;
}

pub fn makeDirIfNotExists(dir: []const u8) !void {
    var flag1 = true;
    std.fs.cwd().access(dir, .{}) catch |err| {
        flag1 = if (err == error.FileNotFound) false else true;
    };
    if (flag1 == false) {
        try std.fs.cwd().makeDir("test-tmp");
    }
}

pub fn saveDataInFile(data: []u8, path: []const u8) !void {
    var flag1 = true;
    std.fs.cwd().access(path, .{}) catch |err| {
        flag1 = if (err == error.FileNotFound) false else true;
    };

    if (flag1 == false) {
        const file = try std.fs.cwd().createFile(path, .{ .read = true });
        defer file.close();

        try file.writeAll(data);
    } else {
        const file = try std.fs.cwd().openFile(path, .{ .mode = .write_only });
        defer file.close();

        try file.writeAll(data);
    }
}

pub fn readDataFromFile(path: []const u8, alloc: std.mem.Allocator) ![]const u8 {
    return try std.fs.cwd().readFileAlloc(alloc, path, 1 << 20);
}
