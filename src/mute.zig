const std = @import("std");

const entry = @import("entry.zig");

pub const std_options: std.Options = entry.std_options;

pub fn main() u8 {
    return entry.run(.capture);
}
