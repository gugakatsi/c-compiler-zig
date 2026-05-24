const std = @import("std");

pub const UUID = struct {
    uuid: i32 = 0,

    pub fn getUid(self: *UUID) i32 {
        self.uuid = self.uuid + 1;
        return self.uuid;
    }

    pub fn reset(self: *UUID) void {
        self.uuid = 0;
    }

    pub fn setOffset(self: *UUID, offset: i32) void {
        self.uuid = offset;
    }
};
