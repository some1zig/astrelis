// asttime: UPTIME MODULEE!!! YAYYY
const std = @import("std");

pub fn detect() ?usize {
    var ts: std.posix.timespec = undefined;
    _ = std.os.linux.clock_gettime(.BOOTTIME, &ts);
    if (ts.sec < 0) return null;
    return @intCast(ts.sec);
}
