const std = @import("std");
const Dir = std.Io.Dir;
const Allocator = std.mem.Allocator;

pub const CFileHelper = struct {
    /// Returns owned paths for regular files directly inside path.
    /// Free each path and the outer slice, or use freeFileNames.
    pub fn getFileNamesFromDir(io: std.Io, allocator: Allocator, path: []const u8) ![][]const u8 {
        var list: std.ArrayList([]const u8) = .empty;
        defer list.deinit(allocator);
        errdefer for (list.items) |name| allocator.free(name);

        const dir = try Dir.cwd().openDir(io, path, .{ .iterate = true });
        defer dir.close(io);
        var it = dir.iterate();
        while (try it.next(io)) |entry| {
            if (entry.kind != .file) continue;
            const full = try Dir.path.join(allocator, &.{ path, entry.name });
            errdefer allocator.free(full);
            try list.append(allocator, full);
        }
        return list.toOwnedSlice(allocator);
    }

    pub fn freeFileNames(allocator: Allocator, paths: [][]const u8) void {
        for (paths) |path| allocator.free(path);
        allocator.free(paths);
    }

    pub fn createDir(io: std.Io, path: []const u8) !void {
        try Dir.cwd().createDirPath(io, path);
    }

    pub fn deleteDirIfExists(io: std.Io, path: []const u8) !void {
        try deleteDir(io, path);
    }

    /// Recursive. Only use with a trusted, disposable output path.
    pub fn deleteDir(io: std.Io, path: []const u8) !void {
        try Dir.cwd().deleteTree(io, path);
    }

    pub fn clearDir(io: std.Io, path: []const u8) !void {
        try deleteDirIfExists(io, path);
        try createDir(io, path);
    }

    pub fn saveDataInFile(io: std.Io, data: []const u8, path: []const u8) !void {
        try Dir.cwd().writeFile(io, .{
            .sub_path = path,
            .data = data,
            .flags = .{ .truncate = true },
        });
    }

    pub fn writeFileIntoDir(io: std.Io, dir_path: []const u8, file_name: []const u8, content: []const u8) !void {
        try createDir(io, dir_path);
        const dir = try Dir.cwd().openDir(io, dir_path, .{});
        defer dir.close(io);
        try dir.writeFile(io, .{
            .sub_path = file_name,
            .data = content,
            .flags = .{ .truncate = true },
        });
    }

    /// Caller owns the returned bytes.
    pub fn readFile(io: std.Io, allocator: Allocator, path: []const u8) ![]u8 {
        return Dir.cwd().readFileAlloc(io, path, allocator, .unlimited);
    }
};

const t = std.testing;

test "create nested output, overwrite with shorter data and read back" {
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(t.io, ".", t.allocator);
    defer t.allocator.free(root);
    const path = try Dir.path.join(t.allocator, &.{ root, "nested", "output" });
    defer t.allocator.free(path);
    try CFileHelper.writeFileIntoDir(t.io, path, "main.s", "long assembly");
    try CFileHelper.writeFileIntoDir(t.io, path, "main.s", "short");
    const file = try Dir.path.join(t.allocator, &.{ path, "main.s" });
    defer t.allocator.free(file);
    try CFileHelper.saveDataInFile(t.io, "ret", file);
    const bytes = try CFileHelper.readFile(t.io, t.allocator, file);
    defer t.allocator.free(bytes);
    try t.expectEqualStrings("ret", bytes);
}

test "list regular files only and clear a temporary output directory" {
    var tmp = t.tmpDir(.{});
    defer tmp.cleanup();
    const root = try tmp.dir.realPathFileAlloc(t.io, ".", t.allocator);
    defer t.allocator.free(root);
    const path = try Dir.path.join(t.allocator, &.{ root, "out" });
    defer t.allocator.free(path);
    try CFileHelper.writeFileIntoDir(t.io, path, "a.c", "int x;");
    try tmp.dir.createDirPath(t.io, "out/sub");
    const names = try CFileHelper.getFileNamesFromDir(t.io, t.allocator, path);
    defer CFileHelper.freeFileNames(t.allocator, names);
    try t.expectEqual(@as(usize, 1), names.len);
    try t.expectEqualStrings("a.c", Dir.path.basename(names[0]));
    try CFileHelper.clearDir(t.io, path);
    const empty = try CFileHelper.getFileNamesFromDir(t.io, t.allocator, path);
    defer CFileHelper.freeFileNames(t.allocator, empty);
    try t.expect(empty.len == 0);
    try CFileHelper.deleteDir(t.io, path);
    try CFileHelper.deleteDirIfExists(t.io, path);
    try t.expectError(error.FileNotFound, CFileHelper.getFileNamesFromDir(t.io, t.allocator, path));
}
