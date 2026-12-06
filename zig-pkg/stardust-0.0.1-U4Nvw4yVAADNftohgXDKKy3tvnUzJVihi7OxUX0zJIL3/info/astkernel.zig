const std = @import("std");

pub fn getKernelRelease(out: *[64]u8) ?[]const u8 {
    var utsname: std.posix.utsname = undefined;
    const rc = std.os.linux.uname(&utsname);
    if (std.posix.errno(rc) != .SUCCESS) return null;

    const sysEnd = std.mem.indexOfScalar(u8, &utsname.sysname, 0) orelse utsname.sysname.len;
    const relEnd = std.mem.indexOfScalar(u8, &utsname.release, 0) orelse utsname.release.len;
    const sys = utsname.sysname[0..sysEnd];
    const rel = utsname.release[0..relEnd];

    var pos: usize = 0;
    if (pos + sys.len + 1 > out.len) return null;
    @memcpy(out[pos..][0..sys.len], sys);
    pos += sys.len;
    out[pos] = ' ';
    pos += 1;

    const dash = std.mem.indexOfScalar(u8, rel, '-') orelse rel.len;
    const ver = rel[0..dash];
    if (pos + ver.len > out.len) return null;
    @memcpy(out[pos..][0..ver.len], ver);
    pos += ver.len;

    var lower: [65]u8 = undefined;
    const scan_len = @min(rel.len, lower.len);
    for (rel[0..scan_len], 0..) |c, i| {
        lower[i] = std.ascii.toLower(c);
    }
    if (std.mem.indexOf(u8, lower[0..scan_len], "android") != null) {
        const suffix = "-Android";
        if (pos + suffix.len > out.len) return null;
        @memcpy(out[pos..][0..suffix.len], suffix);
        pos += suffix.len;
    }

    return out[0..pos];
}
