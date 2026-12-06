//! astout: buffered stdout. Collects output and flushes it in as few
//! write syscalls as possible (normally one).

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
        if (signed <= 0) break; // error, give up
        off += rc;
    }
    out.len = 0;
}

pub fn writeStr(s: []const u8) void {
    _ = std.os.linux.write(1, s.ptr, s.len);
}
pub fn writeStrErr(s: []const u8) void {
    _ = std.os.linux.write(2, s.ptr, s.len);
}

pub fn writeInt(n: usize) void {
    var buf: [32]u8 = undefined;
    var i: usize = buf.len;
    var v = n;
    if (v == 0) {
        writeStr("0");
        return;
    }
    while (v > 0) : (v /= 10) {
        i -= 1;
        buf[i] = @intCast('0' + (v % 10));
    }
    writeStr(buf[i..]);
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

    // didn't fit in the remaining space: flush and try the whole buffer
    flush(out);
    if (std.fmt.bufPrint(&out.data, fmt, args)) |s| {
        out.len = s.len;
    } else |_| {
        // a single formatted piece bigger than the buffer is dropped
    }
}

test "writeStrBuf and writeStrFmt accumulate" {
    var out = OutBuf{};
    writeStrBuf(&out, "ab");
    writeStrFmt(&out, "{s}-{d}", .{ "cd", 42 });
    try std.testing.expectEqualStrings("abcd-42", out.data[0..out.len]);
}
