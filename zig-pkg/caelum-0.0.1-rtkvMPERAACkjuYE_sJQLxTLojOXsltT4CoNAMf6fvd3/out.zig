//! Buffered stdout writer for Caelum.

const std = @import("std");

pub const OutBuf = struct {
    data: [4096]u8 = undefined,
    len: usize = 0,
};

pub fn flush(out: *OutBuf) void {
    var off: usize = 0;
    while (off < out.len) {
        const rc = std.os.linux.write(1, out.data[off..].ptr, out.len - off);
        const signed: isize = @bitCast(rc);
        if (signed == -4) continue; // EINTR
        if (signed <= 0) break;
        off += rc;
    }
    out.len = 0;
}

pub fn writeStrBuf(out: *OutBuf, s: []const u8) void {
    var rest = s;
    while (rest.len > 0) {
        if (out.len == out.data.len) flush(out);
        const n = @min(rest.len, out.data.len - out.len);
        @memcpy(out.data[out.len..][0..n], rest[0..n]);
        out.len += n;
        rest = rest[n..];
    }
}

pub fn writeStrFmt(out: *OutBuf, comptime fmt: []const u8, args: anytype) void {
    if (std.fmt.bufPrint(out.data[out.len..], fmt, args)) |s| {
        out.len += s.len;
        return;
    } else |_| {}

    flush(out);
    if (std.fmt.bufPrint(&out.data, fmt, args)) |s| {
        out.len = s.len;
    } else |_| {}
}
