//! astmem: memory detection from /proc/meminfo.

const std = @import("std");

pub const Memory = struct {
    total: u64 = 0,
    free: u64 = 0,
    available: u64 = 0,
    buffers: u64 = 0,
    cached: u64 = 0,
    reclaimable: u64 = 0,
    swapTotal: u64 = 0,
    swapFree: u64 = 0,
    hasAvailable: bool = false,

    pub fn used(self: Memory) u64 {
        if (self.hasAvailable) return self.total -| self.available;
        return self.total -| (self.free +| self.buffers +| self.cached +| self.reclaimable);
    }

    pub fn swapUsed(self: Memory) u64 {
        return self.swapTotal -| self.swapFree;
    }

    pub fn percentUsed(self: Memory) u64 {
        if (self.total == 0) return 0;
        return (self.used() *| 100 +| self.total / 2) / self.total;
    }
};

fn readFile(io: std.Io, path: []const u8, buf: []u8) ?usize {
    const file = std.Io.Dir.cwd().openFile(io, path, .{}) catch return null;
    defer file.close(io);

    var len: usize = 0;
    while (len < buf.len) {
        const rc = std.os.linux.read(file.handle, buf[len..].ptr, buf.len - len);
        const signed: isize = @bitCast(rc);
        if (signed == -4) continue; // EINTR
        if (signed < 0) return null;
        if (rc == 0) break;
        len += rc;
    }
    return len;
}

fn parseKb(rest: []const u8) ?u64 {
    var i: usize = 0;
    while (i < rest.len and (rest[i] == ' ' or rest[i] == '\t')) i += 1;

    var v: u64 = 0;
    var digits: usize = 0;
    while (i < rest.len and rest[i] >= '0' and rest[i] <= '9') : (i += 1) {
        v = v * 10 + (rest[i] - '0');
        digits += 1;
        if (digits > 18) return null; // would overflow, treat as garbage
    }
    if (digits == 0) return null;
    return v;
}

pub fn parseMeminfo(text: []const u8) Memory {
    var m = Memory{};
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |line| {
        const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
        const key = line[0..colon];
        const kb = parseKb(line[colon + 1 ..]) orelse continue;
        const bytes = kb *| 1024;

        if (std.mem.eql(u8, key, "MemTotal")) {
            m.total = bytes;
        } else if (std.mem.eql(u8, key, "MemFree")) {
            m.free = bytes;
        } else if (std.mem.eql(u8, key, "MemAvailable")) {
            m.available = bytes;
            m.hasAvailable = true;
        } else if (std.mem.eql(u8, key, "Buffers")) {
            m.buffers = bytes;
        } else if (std.mem.eql(u8, key, "Cached")) {
            m.cached = bytes;
        } else if (std.mem.eql(u8, key, "SReclaimable")) {
            m.reclaimable = bytes;
        } else if (std.mem.eql(u8, key, "SwapTotal")) {
            m.swapTotal = bytes;
        } else if (std.mem.eql(u8, key, "SwapFree")) {
            m.swapFree = bytes;
        }
    }
    return m;
}

pub fn detect(io: std.Io) ?Memory {
    var buf: [8192]u8 = undefined;
    const n = readFile(io, "/proc/meminfo", &buf) orelse return null;
    const m = parseMeminfo(buf[0..n]);
    if (m.total == 0) return null;
    return m;
}

/// "7.45 GiB" or "512.00 MiB", integer math only, no allocation.
pub fn formatSize(out: *[32]u8, bytes: u64) []const u8 {
    const gib: u64 = 1 << 30;
    const mib: u64 = 1 << 20;
    const useGib = bytes >= gib;
    const div: u64 = if (useGib) gib else mib;
    const unit: []const u8 = if (useGib) " GiB" else " MiB";

    const scaled = (bytes * 100 + div / 2) / div;
    var whole = scaled / 100;
    const frac = scaled % 100;

    var tmp: [20]u8 = undefined;
    var n: usize = 0;
    if (whole == 0) {
        tmp[0] = '0';
        n = 1;
    }
    while (whole > 0) : (whole /= 10) {
        tmp[n] = @intCast('0' + whole % 10);
        n += 1;
    }

    var len: usize = 0;
    while (n > 0) {
        n -= 1;
        out[len] = tmp[n];
        len += 1;
    }
    out[len] = '.';
    out[len + 1] = @intCast('0' + frac / 10);
    out[len + 2] = @intCast('0' + frac % 10);
    len += 3;
    @memcpy(out[len..][0..unit.len], unit);
    return out[0 .. len + unit.len];
}

test "parseMeminfo" {
    const sample =
        \\MemTotal:       11823884 kB
        \\MemFree:         1234567 kB
        \\MemAvailable:    5000000 kB
        \\Buffers:            1000 kB
        \\Cached:          2000000 kB
        \\SwapTotal:       4194300 kB
        \\SwapFree:        4000000 kB
        \\SReclaimable:     100000 kB
    ;
    const m = parseMeminfo(sample);
    try std.testing.expectEqual(@as(u64, 11823884 * 1024), m.total);
    try std.testing.expectEqual(@as(u64, (11823884 - 5000000) * 1024), m.used());
    try std.testing.expectEqual(@as(u64, (4194300 - 4000000) * 1024), m.swapUsed());
}

test "formatSize" {
    var b: [32]u8 = undefined;
    try std.testing.expectEqualStrings("1.00 GiB", formatSize(&b, 1 << 30));
    try std.testing.expectEqualStrings("7.45 GiB", formatSize(&b, 8_000_000_000));
    try std.testing.expectEqualStrings("512.00 MiB", formatSize(&b, 512 << 20));
    try std.testing.expectEqualStrings("0.00 MiB", formatSize(&b, 0));
}
