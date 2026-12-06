//! astpkg: package counts from dpkg and pacman databases.
//! No allocator, no libc. Returns null if the database doesn't exist.

const std = @import("std");

pub const Pkgs = struct {
    dpkg: ?u32 = null,
    pacman: ?u32 = null,
};

fn countDpkgStatus(text: []const u8) u32 {
    var count: u32 = 0;
    var lines = std.mem.splitScalar(u8, text, '\n');
    var in_installed_block = false;
    while (lines.next()) |line| {
        if (std.mem.startsWith(u8, line, "Package: ")) {
            in_installed_block = false;
        } else if (std.mem.startsWith(u8, line, "Status: ")) {
            if (std.mem.indexOf(u8, line, "install ok installed") != null) {
                in_installed_block = true;
                count += 1;
            }
        }
    }
    return count;
}

fn countDpkgFile(io: std.Io, path: []const u8) ?u32 {
    var buf: [256 * 1024]u8 = undefined;
    const file = std.Io.Dir.cwd().openFile(io, path, .{}) catch return null;
    defer file.close(io);
    var n: usize = 0;
    while (n < buf.len) {
        const read = std.os.linux.read(file.handle, buf[n..].ptr, buf.len - n);
        const signed: isize = @bitCast(read);
        if (signed <= 0) break;
        n += @intCast(signed);
        if (n >= buf.len) break;
    }
    if (n == 0) return null;
    return countDpkgStatus(buf[0..n]);
}

pub fn countDpkg(io: std.Io) ?u32 {
    // Termux first, then normal Linux
    if (countDpkgFile(io, "/data/data/com.termux/files/usr/var/lib/dpkg/status")) |c| return c;
    if (countDpkgFile(io, "/var/lib/dpkg/status")) |c| return c;
    return null;
}

pub fn countPacman(io: std.Io) ?u32 {
    const paths = [_][]const u8{
        "/data/data/com.termux/files/usr/var/lib/pacman/local",
        "/var/lib/pacman/local",
    };
    for (paths) |path| {
        var dir = std.Io.Dir.cwd().openDir(io, path, .{ .iterate = true }) catch continue;
        defer dir.close(io);
        var count: u32 = 0;
        var it = dir.iterate();
        while (it.next(io) catch null) |entry| {
            if (entry.kind == .directory) count += 1;
        }
        if (count > 0) return count;
    }
    return null;
}

pub fn detect(io: std.Io) Pkgs {
    return .{
        .dpkg = countDpkg(io),
        .pacman = countPacman(io),
    };
}

test "dpkg count" {
    const text =
        \\Package: zig
        \\Status: install ok installed
        \\
        \\Package: foo
        \\Status: deinstall ok config-files
        \\
        \\Package: bar
        \\Status: install ok installed
        \\
    ;
    try std.testing.expectEqual(@as(u32, 2), countDpkgStatus(text));
}
