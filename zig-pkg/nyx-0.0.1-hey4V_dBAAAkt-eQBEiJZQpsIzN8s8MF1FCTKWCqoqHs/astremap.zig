//! astreMap: parses Android's /dev/__properties__/property_info trie
//! to map a property name to its SELinux context file.

const std = @import("std");
const vxrt = @import("vxrt.zig");

pub const Header = struct {
    version: u32,
    min_version: u32,
    size: u32,
    contexts_off: u32,
    types_off: u32,
    root_off: u32,
};

pub fn rd(mem: []const u8, off: usize) ?u32 {
    if (off > mem.len or mem.len - off < 4) return null;
    return std.mem.readInt(u32, mem[off..][0..4], .little);
}

pub fn parseHeader(mem: []const u8) ?Header {
    const h = Header{
        .version = rd(mem, 0x00) orelse return null,
        .min_version = rd(mem, 0x04) orelse return null,
        .size = rd(mem, 0x08) orelse return null,
        .contexts_off = rd(mem, 0x0c) orelse return null,
        .types_off = rd(mem, 0x10) orelse return null,
        .root_off = rd(mem, 0x14) orelse return null,
    };
    if (h.min_version > 1 or h.size != mem.len) return null;
    return h;
}

pub fn contextName(mem: []const u8, h: Header, idx: u32) ?[]const u8 {
    const count = rd(mem, h.contexts_off) orelse return null;
    if (idx >= count) return null;
    const elem_off = @as(usize, h.contexts_off) + 4 + @as(usize, idx) * 4;
    const str_off = rd(mem, elem_off) orelse return null;
    if (str_off >= mem.len) return null;
    return std.mem.sliceTo(mem[str_off..], 0);
}

const none: u32 = 0xffffffff;

const Entry = struct { name: []const u8, ctx: u32, ty: u32 };

const Node = struct {
    entry_off: u32,
    nchild: u32,
    child_off: u32,
    nprefix: u32,
    prefix_off: u32,
    nexact: u32,
    exact_off: u32,
};

pub const Result = struct { ctx: u32 = none, ty: u32 = none };

fn at(base: u32, i: u32) usize {
    return @as(usize, base) + @as(usize, i) * 4;
}

fn entryAt(mem: []const u8, off: usize) ?Entry {
    const name_off = rd(mem, off) orelse return null;
    const name_len = rd(mem, off + 4) orelse return null;
    const ctx = rd(mem, off + 8) orelse return null;
    const ty = rd(mem, off + 12) orelse return null;
    const start: usize = @intCast(name_off);
    const len: usize = @intCast(name_len);
    if (start > mem.len or len > mem.len - start) return null;
    return .{ .name = mem[start..][0..len], .ctx = ctx, .ty = ty };
}

fn nodeAt(mem: []const u8, off: usize) ?Node {
    return .{
        .entry_off = rd(mem, off) orelse return null,
        .nchild = rd(mem, off + 4) orelse return null,
        .child_off = rd(mem, off + 8) orelse return null,
        .nprefix = rd(mem, off + 12) orelse return null,
        .prefix_off = rd(mem, off + 16) orelse return null,
        .nexact = rd(mem, off + 20) orelse return null,
        .exact_off = rd(mem, off + 24) orelse return null,
    };
}

fn findChild(mem: []const u8, node: Node, seg: []const u8) ?Node {
    var i: u32 = 0;
    while (i < node.nchild) : (i += 1) {
        const coff = rd(mem, at(node.child_off, i)) orelse return null;
        const child = nodeAt(mem, coff) orelse return null;
        const e = entryAt(mem, child.entry_off) orelse return null;
        if (std.mem.eql(u8, e.name, seg)) return child;
    }
    return null;
}

pub fn lookup(mem: []const u8, h: Header, name: []const u8) ?Result {
    var res = Result{};
    var node = nodeAt(mem, h.root_off) orelse return null;
    var rest = name;

    while (true) {
        const e = entryAt(mem, node.entry_off) orelse return null;
        if (e.ctx != none) res.ctx = e.ctx;
        if (e.ty != none) res.ty = e.ty;

        var i: u32 = 0;
        while (i < node.nprefix) : (i += 1) {
            const poff = rd(mem, at(node.prefix_off, i)) orelse return null;
            const p = entryAt(mem, poff) orelse return null;
            if (p.name.len > rest.len) continue;
            if (std.mem.eql(u8, rest[0..p.name.len], p.name)) {
                if (p.ctx != none) res.ctx = p.ctx;
                if (p.ty != none) res.ty = p.ty;
                break;
            }
        }

        const dot = std.mem.indexOfScalar(u8, rest, '.') orelse break;
        node = findChild(mem, node, rest[0..dot]) orelse break;
        rest = rest[dot + 1 ..];
    }

    var j: u32 = 0;
    while (j < node.nexact) : (j += 1) {
        const eoff = rd(mem, at(node.exact_off, j)) orelse return null;
        const x = entryAt(mem, eoff) orelse return null;
        if (std.mem.eql(u8, x.name, rest)) {
            if (x.ctx != none) res.ctx = x.ctx;
            if (x.ty != none) res.ty = x.ty;
            break;
        }
    }
    return res;
}

pub fn forEachContext(
    mem: []const u8,
    h: Header,
    callback: fn (ctx_name: []const u8) void,
) void {
    const count = rd(mem, h.contexts_off) orelse return;
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        const name = contextName(mem, h, i) orelse continue;
        callback(name);
    }
}

pub fn printErr(msg: []const u8) void {
    vxrt.writeStrErr(msg);
}
