// astname: this file just detetcts the username and hostname.
const std = @import("std");
pub fn detectUser(init: std.process.Init) ?[]const u8 {
    if (init.environ_map.get("USER")) |user| {
        return user;
    }
    return null;
}
pub fn detectHost(buf: *[std.posix.HOST_NAME_MAX]u8) ?[]const u8 {
    if (std.posix.gethostname(buf)) |hostname| {
        if (hostname.len > 0) {
            return hostname;
        }
    } else |_| {}
    return null;
}
