// Caelum: Its the engine for handling printing logo with the Info.
const std = @import("std");
const astout = @import("out.zig");

pub inline fn isComptime(val: anytype) bool {
    return @TypeOf(.{val}).is_comptime;
}

pub fn visibleWidth(line: []const u8) usize {
    var width: usize = 0;
    var i: usize = 0;
    while (i < line.len) {
        if (line[i] == 0x1b and i + 1 < line.len and line[i + 1] == '[') {
            i += 2;
            while (i < line.len and line[i] != 'm') {
                i += 1;
            }
            if (i < line.len) i += 1;
            continue;
        }
        if (line[i] >= 0x80 and line[i] <= 0xBF) {
            i += 1;
            continue;
        }
        width += 1;
        i += 1;
    }
    return width;
}

pub fn maxLogoWidth(logo: anytype) usize {
    var max: usize = 0;
    var lines = std.mem.splitScalar(u8, logo, '\n');
    while (lines.next()) |line| {
        const w = visibleWidth(line);
        if (w > max) max = w;
    }
    return max;
}

pub fn writeLogoWithInfo(logo: anytype, info: []const []const u8) void {
    var out = astout.OutBuf{};
    const max_w = maxLogoWidth(logo);
    var logo_lines = std.mem.splitScalar(u8, logo, '\n');
    var i: usize = 0;
    while (logo_lines.next()) |logo_line| : (i += 1) {
        const info_line: []const u8 = if (i < info.len) info[i] else "";
        const pad = max_w - visibleWidth(logo_line);
        astout.writeStrBuf(&out, logo_line);
        var p: usize = 0;
        while (p < pad) : (p += 1) {
            astout.writeStrBuf(&out, " ");
        }
        astout.writeStrBuf(&out, "  ");
        astout.writeStrBuf(&out, info_line);
        astout.writeStrBuf(&out, "\n");
    }
    astout.flush(&out);
}

pub const Info = struct {
    bufs: [16][256]u8 = undefined,
    lines: [16][]const u8 = undefined,
    count: usize = 0,

    pub fn add(self: *Info, line: []const u8) void {
        self.lines[self.count] = line;
        self.count += 1;
    }

    pub fn addFmt(self: *Info, comptime fmt: []const u8, args: anytype) void {
        const buf = &self.bufs[self.count];
        const line = std.fmt.bufPrint(buf, fmt, args) catch unreachable;
        self.lines[self.count] = line;
        self.count += 1;
    }

    pub fn addLabeled(self: *Info, label: []const u8, sep: []const u8, value: []const u8) void {
        self.addFmt("{s}{s} {s}", .{ label, sep, value });
    }

    pub fn addLabeledFmt(self: *Info, label: []const u8, sep: []const u8, comptime fmt: []const u8, args: anytype) void {
        const buf = &self.bufs[self.count];
        var out = astout.OutBuf{};
        astout.writeStrFmt(&out, "{s}{s} ", .{ label, sep });
        astout.writeStrFmt(&out, fmt, args);
        @memcpy(buf[0..out.len], out.data[0..out.len]);
        self.lines[self.count] = buf[0..out.len];
        self.count += 1;
    }

    pub fn slice(self: *Info) []const []const u8 {
        return self.lines[0..self.count];
    }
};
