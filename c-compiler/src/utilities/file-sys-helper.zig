const std = @import("std");

pub const CFileHelper = struct {
    pub fn getFileNamesFromDir(
        allocator: std.mem.Allocator,
        path: []const u8,
    ) ![][]const u8 {
        var list: std.ArrayList([]const u8) = .empty;
        defer list.deinit(allocator);

        var dir = try std.fs.cwd().openDir(path, .{ .iterate = true });
        defer dir.close();

        var it = dir.iterate();

        while (try it.next()) |entry| {
            if (entry.kind != .file) continue;

            const full = try std.fmt.allocPrint(allocator, "{s}/{s}", .{
                path,
                entry.name,
            });

            try list.append(allocator, full); // keep it, DO NOT free here
        }

        return try list.toOwnedSlice(allocator);
    }

    pub fn createDir(path: []const u8) !void {
        std.fs.cwd().makeDir(path) catch |err| switch (err) {
            error.PathAlreadyExists => {},
            else => return err,
        };
    }

    pub fn deleteDirIfExists(path: []const u8) !void {
        try std.fs.cwd().deleteTree(path);
    }

    pub fn deleteDir(path: []const u8) !void {
        try std.fs.cwd().deleteTree(path);
    }

    pub fn clearDir(path: []const u8) !void {
        try deleteDir(path);
        try createDir(path);
    }

    pub fn saveDataInFile(data: []const u8, path: []const u8) !void {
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

    pub fn writeFileIntoDir(
        dir_path: []const u8,
        file_name: []const u8,
        content: []const u8,
    ) !void {
        try createDir(dir_path);

        var dir = try std.fs.cwd().openDir(dir_path, .{});

        defer dir.close();

        try dir.writeFile(.{
            .sub_path = file_name,
            .data = content,
        });
    }

    pub fn readFile(
        allocator: std.mem.Allocator,
        path: []const u8,
    ) ![]u8 {
        return try std.fs.cwd().readFileAlloc(allocator, path, std.math.maxInt(usize));
    }
};
