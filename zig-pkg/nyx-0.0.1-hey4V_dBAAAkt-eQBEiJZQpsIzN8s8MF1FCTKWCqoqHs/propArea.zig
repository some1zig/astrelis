//! propArea: direct translation of Android prop_area.cpp
//! Handles the mmap'd prop_area file: trie nodes + prop_info
const std = @import("std");
const vxrt = @import("vxrt.zig");

pub const dataStart = 128;
pub const areaMagic: u32 = 0x504f5250;
pub const areaVersion: u32 = 0xfc6ed0ab;
pub const btHeader = 20; // namelen, prop, left, right, children
pub const infoHeader = 96; // serial (4) + value (92)
pub const longFlag: u32 = 1 << 16;

fn rd(mem: []const u8, off: usize) ?u32 {
    if (off + 4 > mem.len) return null;
    return std.mem.readInt(u32, mem[off..][0..4], .little);
}

pub const Area = struct {
    mem: []align(std.heap.page_size_min) const u8,
    used: u32,
};

pub fn openArea(mem: []align(std.heap.page_size_min) const u8) ?Area {
    if (mem.len < dataStart) return null;
    const used = rd(mem, 0) orelse return null;
    const magic = rd(mem, 8) orelse return null;
    const version = rd(mem, 12) orelse return null;
    if (magic != areaMagic or version != areaVersion) return null;
    if (dataStart + @as(usize, used) > mem.len) return null;
    return .{ .mem = mem, .used = used };
}

pub fn closeArea(a: Area) void {
    vxrt.unmap(a.mem);
}

pub const Bt = struct {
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

pub const PropInfo = struct {
    name: []const u8,
    value: []const u8,
};

fn readLongValue(a: Area, abs: usize) ?[]const u8 {
    const nameStart = abs + infoHeader;
    if (nameStart >= a.mem.len) return null;
    const nameSlice = a.mem[nameStart..];
    const nameLen = std.mem.indexOfScalar(u8, nameSlice, 0) orelse return null;
    const lenOff = nameStart + nameLen + 1;
    const longLen = rd(a.mem, lenOff) orelse return null;
    const valueStart = lenOff + 4;
    if (valueStart + longLen > a.mem.len) return null;
    return a.mem[valueStart .. valueStart + longLen];
}

fn readPropInfo(a: Area, off: u32) ?PropInfo {
    if (@as(usize, off) + infoHeader > a.used) return null;
    const abs = dataStart + @as(usize, off);
    const serial = rd(a.mem, abs) orelse return null;
    if (serial & longFlag != 0) {
        const value = readLongValue(a, abs) orelse return null;
        return .{ .name = "", .value = value };
    }
    const value = a.mem[abs + 4 ..][0..92];
    const n = std.mem.indexOfScalar(u8, value, 0) orelse value.len;
    return .{ .name = "", .value = value[0..n] };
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
    if (serial & longFlag != 0) {
        const value = readLongValue(a, abs) orelse return null;
        if (value.len > out.len) return null;
        @memcpy(out[0..value.len], value);
        return out[0..value.len];
    }

    const value = a.mem[abs + 4 ..][0..92];
    const n = std.mem.indexOfScalar(u8, value, 0) orelse value.len;
    @memcpy(out[0..n], value[0..n]);
    return out[0..n];
}

pub fn forEach(a: Area, callback: fn (name: []const u8, value: []const u8) void) void {
    const root = btAt(a, 0) orelse return;
    forEachNode(a, root, "", callback);
}

fn forEachNode(
    a: Area,
    node: Bt,
    prefix: []const u8,
    callback: fn (name: []const u8, value: []const u8) void,
) void {
    var buf: [92]u8 = undefined;
    var len: usize = 0;
    const need_dot: usize = if (prefix.len != 0) 1 else 0;
    if (prefix.len + need_dot + node.name.len > buf.len) return;

    if (prefix.len != 0) {
        @memcpy(buf[0..prefix.len], prefix);
        len = prefix.len;
        buf[len] = '.';
        len += 1;
    }
    @memcpy(buf[len..][0..node.name.len], node.name);
    len += node.name.len;
    const full_name = buf[0..len];

    if (node.left != 0) {
        if (btAt(a, node.left)) |left| forEachNode(a, left, prefix, callback);
    }
    if (node.prop != 0) {
        if (readPropInfo(a, node.prop)) |info| {
            callback(full_name, info.value);
        }
    }
    if (node.children != 0) {
        if (btAt(a, node.children)) |child| forEachNode(a, child, full_name, callback);
    }
    if (node.right != 0) {
        if (btAt(a, node.right)) |right| forEachNode(a, right, prefix, callback);
    }
}
