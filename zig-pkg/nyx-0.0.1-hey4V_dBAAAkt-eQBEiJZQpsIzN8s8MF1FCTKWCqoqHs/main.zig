//! astprop: reads property values from a Bionic prop_area file
//! (the files in /dev/__properties__/ other than property_info).
//! Zig, no libc. Faster, lighter, more portable than getprop.

const vxrt = @import("vxrt.zig");
const astremap = @import("astremap.zig");
const propArea = @import("propArea.zig");

const propDir = "/dev/__properties__/";

/// The returned slice points into `out`, so it stays valid after the files are unmapped.
pub fn readProp(prop: []const u8, out: *[92]u8) ![]const u8 {
    const area = try openAreaForProp(prop);
    defer vxrt.unmap(area.mem);

    return propArea.getProp(area, prop, out) orelse error.PropertyNotFound;
}

pub fn listAll(callback: fn (name: []const u8, value: []const u8) void) !void {
    const infoFd = vxrt.openRead(propDir ++ "property_info") orelse return error.CannotOpenPropertyInfo;
    defer vxrt.closeFd(infoFd);

    const infoSize = vxrt.fileSize(infoFd) orelse return error.CannotMapPropertyInfo;
    const info = vxrt.mapShared(infoFd, infoSize) orelse return error.CannotMapPropertyInfo;
    defer vxrt.unmap(info);

    const h = astremap.parseHeader(info) orelse return error.UnknownPropertyInfoFormat;
    const count = astremap.rd(info, h.contexts_off) orelse return error.UnknownPropertyInfoFormat;

    var idx: u32 = 0;
    while (idx < count) : (idx += 1) {
        const ctx = astremap.contextName(info, h, idx) orelse continue;

        var pathBuf: [92]u8 = undefined;
        if (propDir.len + ctx.len + 1 > pathBuf.len) continue;
        @memcpy(pathBuf[0..propDir.len], propDir);
        @memcpy(pathBuf[propDir.len..][0..ctx.len], ctx);
        pathBuf[propDir.len + ctx.len] = 0;
        const pathZ: [*:0]const u8 = @ptrCast(pathBuf[0 .. propDir.len + ctx.len + 1]);

        const fd = vxrt.openRead(pathZ) orelse continue;
        defer vxrt.closeFd(fd);

        const size = vxrt.fileSize(fd) orelse continue;
        const mem = vxrt.mapShared(fd, size) orelse continue;
        defer vxrt.unmap(mem);

        const area = propArea.openArea(mem) orelse continue;
        propArea.forEach(area, callback);
    }
}

fn openAreaForProp(prop: []const u8) !propArea.Area {
    const infoFd = vxrt.openRead(propDir ++ "property_info") orelse return error.CannotOpenPropertyInfo;
    defer vxrt.closeFd(infoFd);

    const infoSize = vxrt.fileSize(infoFd) orelse return error.CannotMapPropertyInfo;
    const info = vxrt.mapShared(infoFd, infoSize) orelse return error.CannotMapPropertyInfo;
    defer vxrt.unmap(info);

    const h = astremap.parseHeader(info) orelse return error.UnknownPropertyInfoFormat;
    const r = astremap.lookup(info, h, prop) orelse return error.PropertyNotInTrie;
    const ctx = astremap.contextName(info, h, r.ctx) orelse return error.ContextOutOfRange;

    var pathBuf: [92]u8 = undefined;
    if (propDir.len + ctx.len + 1 > pathBuf.len) return error.ContextNameTooLong;
    @memcpy(pathBuf[0..propDir.len], propDir);
    @memcpy(pathBuf[propDir.len..][0..ctx.len], ctx);
    pathBuf[propDir.len + ctx.len] = 0;
    const pathZ: [*:0]const u8 = @ptrCast(pathBuf[0 .. propDir.len + ctx.len + 1]);

    const fd = vxrt.openRead(pathZ) orelse return error.CannotOpenContextFile;
    defer vxrt.closeFd(fd);

    const size = vxrt.fileSize(fd) orelse return error.CannotMapContextFile;
    const mem = vxrt.mapShared(fd, size) orelse return error.CannotMapContextFile;

    return propArea.openArea(mem) orelse error.NotAPropArea;
}
