const std = @import("std");

// Checks files and directories.
pub fn ifFileExists(
    io: std.Io,
    path: []const u8,
) !bool {
    std.Io.Dir.cwd().access(io, path, .{}) catch |err| switch (err) {
        error.FileNotFound => return false,
        else => return err,
    };

    return true;
}

pub fn makeDirIfNotExists(
    io: std.Io,
    dir: []const u8,
) !void {
    try std.Io.Dir.cwd().createDirPath(io, dir);
}

pub fn saveDataInFile(
    io: std.Io,
    data: []const u8,
    path: []const u8,
) !void {
    try std.Io.Dir.cwd().writeFile(io, .{
        .sub_path = path,
        .data = data,
        .flags = .{
            .truncate = true,
        },
    });
}

pub fn readDataFromFile(
    io: std.Io,
    path: []const u8,
    alloc: std.mem.Allocator,
) ![]const u8 {
    return std.Io.Dir.cwd().readFileAlloc(
        io,
        path,
        alloc,
        .limited(1 << 20),
    );
}
