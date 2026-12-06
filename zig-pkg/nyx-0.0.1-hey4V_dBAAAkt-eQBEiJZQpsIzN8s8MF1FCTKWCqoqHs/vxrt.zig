const std = @import("std");
const linux = std.os.linux;

pub const OutBuf = struct {
    data: [4096]u8 = undefined,
    len: usize = 0,
};

pub fn flush(out: *OutBuf) void {
    if (out.len == 0) return;
    _ = linux.write(1, &out.data, out.len);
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

pub fn writeStr(s: []const u8) void {
    _ = linux.write(1, s.ptr, s.len);
}

pub fn writeStrErr(s: []const u8) void {
    _ = linux.write(2, s.ptr, s.len);
}

pub fn openRead(path_z: [*:0]const u8) ?i32 {
    const rc = linux.open(path_z, .{ .ACCMODE = .RDONLY }, 0);
    const signed: isize = @bitCast(rc);
    if (signed < 0) return null;
    return @intCast(signed);
}

pub fn fileSize(fd: i32) ?usize {
    const end_rc = linux.lseek(fd, 0, linux.SEEK.END);
    const end_signed: isize = @bitCast(end_rc);
    if (end_signed <= 0) return null;
    _ = linux.lseek(fd, 0, linux.SEEK.SET);
    return @intCast(end_signed);
}

pub fn closeFd(fd: i32) void {
    _ = linux.close(fd);
}

pub fn mapShared(fd: i32, len: usize) ?[]align(std.heap.page_size_min) u8 {
    if (len == 0) return null;
    const rc = linux.mmap(
        null,
        len,
        linux.PROT{ .READ = true },
        .{ .TYPE = .SHARED },
        fd,
        0,
    );
    const signed: isize = @bitCast(rc);
    if (signed < 0) return null;
    const ptr: [*]align(std.heap.page_size_min) u8 = @ptrFromInt(rc);
    return ptr[0..len];
}

pub fn unmap(mem: []align(std.heap.page_size_min) const u8) void {
    _ = linux.munmap(mem.ptr, mem.len);
}
