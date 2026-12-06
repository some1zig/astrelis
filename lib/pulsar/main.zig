//! pulsar: reads property values from a Bionic prop_area file
//! (the files in /dev/__properties__/ other than property_info).

const std = @import("std");
const astremap = @import("astremap.zig");

const dataStart = 128;
const areaMagic: u32 = 0x504f5250;
const areaVersion: u32 = 0xfc6ed0ab;
const btHeader = 20; // namelen, prop, left, right, children
const infoHeader = 96; // serial (4) + value (92)
const longFlag: u32 = 1 << 16;

fn rd(mem: []const u8, off: usize) ?u32 {
    if (off + 4 > mem.len) return null;
    return std.mem.readInt(u32, mem[off..][0..4], .little);
}

pub const Area = struct {
    mem: []const u8,
    used: u32,
};

pub fn openArea(mem: []const u8) ?Area {
    if (mem.len < dataStart) return null;
    const used = rd(mem, 0) orelse return null;
    const magic = rd(mem, 8) orelse return null;
    const version = rd(mem, 12) orelse return null;
    if (magic != areaMagic or version != areaVersion) return null;
    if (dataStart + @as(usize, used) > mem.len) return null;
    return .{ .mem = mem, .used = used };
}

const Bt = struct {
    nameLen: u32,
    prop: u32,
    left: u32,
    right: u32,
    children: u32,
    name: []const u8,
};

fn btAt(a: Area, off: u32) ?Bt {
    if (@as(usize, off) + btHeader > a.used) return null;
    const abs = dataStart + @as(usize, off);
    const nameLen = rd(a.mem, abs) orelse return null;
    const nameStart = abs + btHeader;
    if (nameStart + nameLen > a.mem.len) return null;
    return .{
        .nameLen = nameLen,
        .prop = rd(a.mem, abs + 4) orelse return null,
        .left = rd(a.mem, abs + 8) orelse return null,
        .right = rd(a.mem, abs + 12) orelse return null,
        .children = rd(a.mem, abs + 16) orelse return null,
        .name = a.mem[nameStart..][0..nameLen],
    };
}

fn cmpName(x: []const u8, y: []const u8) std.math.Order {
    if (x.len < y.len) return .lt;
    if (x.len > y.len) return .gt;
    return std.mem.order(u8, x, y);
}

fn findBt(a: Area, start: u32, seg: []const u8) ?Bt {
    var off = start;
    var guard: u32 = 0;
    while (guard < 4096) : (guard += 1) {
        const node = btAt(a, off) orelse return null;
        switch (cmpName(seg, node.name)) {
            .eq => return node,
            .lt => off = node.left,
            .gt => off = node.right,
        }
        if (off == 0) return null;
    }
    return null;
}

const propDir = "/dev/__properties__/";

/// The returned slice points into `out`, so it stays valid after the files are unmapped.
pub fn readProp(io: std.Io, prop: []const u8, out: *[92]u8) ![]const u8 {
    const infoFile = std.Io.Dir.cwd().openFile(io, propDir ++ "property_info", .{}) catch
        return error.CannotOpenPropertyInfo;
    defer infoFile.close(io);

    const infoStat = infoFile.stat(io) catch return error.CannotOpenPropertyInfo;
    const infoSize: usize = @intCast(infoStat.size);

    const info = std.posix.mmap(null, infoSize, .{ .READ = true }, .{ .TYPE = .SHARED }, infoFile.handle, 0) catch
        return error.CannotMapPropertyInfo;
    defer std.posix.munmap(info);

    const h = astremap.parseHeader(info) orelse return error.UnknownPropertyInfoFormat;
    const r = astremap.lookup(info, h, prop) orelse return error.PropertyNotInTrie;
    const ctx = astremap.contextName(info, h, r.ctx) orelse return error.ContextOutOfRange;

    var pathBuf: [256]u8 = undefined;
    if (propDir.len + ctx.len > pathBuf.len) return error.ContextNameTooLong;
    @memcpy(pathBuf[0..propDir.len], propDir);
    @memcpy(pathBuf[propDir.len..][0..ctx.len], ctx);
    const path = pathBuf[0 .. propDir.len + ctx.len];

    const file = std.Io.Dir.cwd().openFile(io, path, .{}) catch return error.CannotOpenContextFile;
    defer file.close(io);

    const stat = file.stat(io) catch return error.CannotOpenContextFile;
    const size: usize = @intCast(stat.size);

    const mem = std.posix.mmap(null, size, .{ .READ = true }, .{ .TYPE = .SHARED }, file.handle, 0) catch
        return error.CannotMapContextFile;
    defer std.posix.munmap(mem);

    const area = openArea(mem) orelse return error.NotAPropArea;
    const val = getProp(area, prop, out) orelse return error.PropertyNotFound;
    return val;
}

pub fn getProp(a: Area, name: []const u8, out: *[92]u8) ?[]const u8 {
    var node = btAt(a, 0) orelse return null;
    var rest = name;

    while (true) {
        const dot = std.mem.indexOfScalar(u8, rest, '.');
        const seg = if (dot) |d| rest[0..d] else rest;
        if (seg.len == 0) return null;
        if (node.children == 0) return null;
        node = findBt(a, node.children, seg) orelse return null;
        if (dot) |d| {
            rest = rest[d + 1 ..];
        } else break;
    }

    if (node.prop == 0) return null;
    if (@as(usize, node.prop) + infoHeader > a.used) return null;
    const abs = dataStart + @as(usize, node.prop);
    const serial = rd(a.mem, abs) orelse return null;
    if (serial & longFlag != 0) return null; // long property: not supported yet

    const value = a.mem[abs + 4 ..][0..92];
    const n = std.mem.indexOfScalar(u8, value, 0) orelse value.len;
    @memcpy(out[0..n], value[0..n]);
    return out[0..n];
}
