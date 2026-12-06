//! astfs: tiny filesystem helpers.

const std = @import("std");

/// Reads a whole file into buf. Works for procfs/sysfs files, whose
/// reported size is 0, by reading until EOF or until buf is full.
pub fn readFile(io: std.Io, path: []const u8, buf: []u8) ?usize {
    const file = std.Io.Dir.cwd().openFile(io, path, .{}) catch return null;
    defer file.close(io);

    var len: usize = 0;
    while (len < buf.len) {
        const rc = std.os.linux.read(file.handle, buf[len..].ptr, buf.len - len);
        const signed: isize = @bitCast(rc);
        if (signed == -4) continue; // EINTR
        if (signed < 0) return null;
        if (rc == 0) break;
        len += rc;
    }
    return len;
}
