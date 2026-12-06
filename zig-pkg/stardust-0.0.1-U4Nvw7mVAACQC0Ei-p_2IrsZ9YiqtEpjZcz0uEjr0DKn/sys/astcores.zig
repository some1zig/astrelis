//! astcores: CPU topology from cpufreq policies. Cores are grouped by max
//! frequency, so no big/LITTLE assumption is made.

const std = @import("std");
const astfs = @import("astfs.zig");

const maxCpus = 256;
const maxGroups = 16;
const policyDir = "/sys/devices/system/cpu/cpufreq/policy";

pub const Group = struct {
    count: u16 = 0,
    maxKhz: u32 = 0,
};

pub const Cores = struct {
    groups: [maxGroups]Group = @splat(.{}),
    nGroups: usize = 0,

    /// Groups sorted by max frequency, highest first.
    pub fn slice(self: *const Cores) []const Group {
        return self.groups[0..self.nGroups];
    }

    pub fn totalCores(self: *const Cores) u32 {
        var total: u32 = 0;
        for (self.slice()) |g| total += g.count;
        return total;
    }

    fn add(self: *Cores, count: u16, khz: u32) void {
        for (self.groups[0..self.nGroups]) |*g| {
            if (g.maxKhz == khz) {
                g.count += count;
                return;
            }
        }
        if (self.nGroups == maxGroups) return;

        var pos = self.nGroups;
        while (pos > 0 and self.groups[pos - 1].maxKhz < khz) : (pos -= 1) {
            self.groups[pos] = self.groups[pos - 1];
        }
        self.groups[pos] = .{ .count = count, .maxKhz = khz };
        self.nGroups += 1;
    }
};

fn parseUint(text: []const u8) ?u32 {
    var i: usize = 0;
    while (i < text.len and (text[i] == ' ' or text[i] == '\n')) i += 1;

    var v: u32 = 0;
    var digits: usize = 0;
    while (i < text.len and text[i] >= '0' and text[i] <= '9') : (i += 1) {
        v = std.math.mul(u32, v, 10) catch return null;
        v = std.math.add(u32, v, text[i] - '0') catch return null;
        digits += 1;
    }
    if (digits == 0) return null;
    return v;
}

/// Last number in text: "0-7\n" -> 7, "0,2-5" -> 5.
fn lastNumber(text: []const u8) ?u32 {
    var last: ?u32 = null;
    var i: usize = 0;
    while (i < text.len) {
        if (text[i] >= '0' and text[i] <= '9') {
            last = parseUint(text[i..]);
            while (i < text.len and text[i] >= '0' and text[i] <= '9') i += 1;
        } else {
            i += 1;
        }
    }
    return last;
}

/// Counts the CPUs in an affected_cpus list ("0 1 2 3 4 5\n") and marks them.
fn markCpus(list: []const u8, seen: *[maxCpus]bool) u16 {
    var count: u16 = 0;
    var i: usize = 0;
    while (i < list.len) {
        if (list[i] >= '0' and list[i] <= '9') {
            var v: usize = 0;
            while (i < list.len and list[i] >= '0' and list[i] <= '9') : (i += 1) {
                v = v *| 10 +| (list[i] - '0');
            }
            if (v < maxCpus) seen[v] = true;
            count += 1;
        } else {
            i += 1;
        }
    }
    return count;
}

fn readPolicyFile(io: std.Io, n: usize, name: []const u8, buf: []u8) ?[]const u8 {
    var path: [96]u8 = undefined;
    const p = std.fmt.bufPrint(&path, policyDir ++ "{d}/{s}", .{ n, name }) catch return null;
    const len = astfs.readFile(io, p, buf) orelse return null;
    return buf[0..len];
}

fn readFreq(io: std.Io, n: usize) ?u32 {
    var buf: [32]u8 = undefined;
    if (readPolicyFile(io, n, "cpuinfo_max_freq", &buf)) |t| {
        const v = parseUint(t) orelse 0;
        if (v > 0) return v;
    }
    if (readPolicyFile(io, n, "scaling_max_freq", &buf)) |t| {
        const v = parseUint(t) orelse 0;
        if (v > 0) return v;
    }
    return null;
}

fn cpuLimit(io: std.Io) usize {
    var buf: [64]u8 = undefined;
    const len = astfs.readFile(io, "/sys/devices/system/cpu/possible", &buf) orelse return maxCpus;
    const hi = lastNumber(buf[0..len]) orelse return maxCpus;
    return @min(@as(usize, hi) + 1, maxCpus);
}

pub fn detect(io: std.Io) ?Cores {
    var cores = Cores{};
    var seen: [maxCpus]bool = @splat(false);
    var buf: [2048]u8 = undefined;
    const limit = cpuLimit(io);

    var n: usize = 0;
    while (n < limit) : (n += 1) {
        if (seen[n]) continue;
        const list = readPolicyFile(io, n, "affected_cpus", &buf) orelse continue;
        const count = markCpus(list, &seen);
        if (count == 0) continue;
        const khz = readFreq(io, n) orelse continue;
        cores.add(count, khz);
    }

    if (cores.nGroups == 0) return null;
    return cores;
}

/// 4608000 kHz -> "4.61 GHz"
pub fn formatGhz(out: *[16]u8, khz: u32) []const u8 {
    const scaled = (@as(u64, khz) * 100 + 500_000) / 1_000_000; // hundredths of a GHz
    return std.fmt.bufPrint(out, "{d}.{d:0>2} GHz", .{ scaled / 100, scaled % 100 }) catch "? GHz";
}

test "add merges equal frequencies and sorts descending" {
    var cores = Cores{};
    cores.add(6, 3628800);
    cores.add(2, 4608000);
    try std.testing.expectEqual(@as(usize, 2), cores.nGroups);
    try std.testing.expectEqual(@as(u32, 4608000), cores.groups[0].maxKhz);
    try std.testing.expectEqual(@as(u16, 2), cores.groups[0].count);
    try std.testing.expectEqual(@as(u32, 8), cores.totalCores());

    cores.add(2, 3628800);
    try std.testing.expectEqual(@as(usize, 2), cores.nGroups);
    try std.testing.expectEqual(@as(u16, 8), cores.groups[1].count);
}

test "markCpus counts and marks" {
    var seen: [maxCpus]bool = @splat(false);
    try std.testing.expectEqual(@as(u16, 6), markCpus("0 1 2 3 4 5\n", &seen));
    try std.testing.expect(seen[5]);
    try std.testing.expect(!seen[6]);
}

test "number parsing" {
    try std.testing.expectEqual(@as(?u32, 3628800), parseUint("3628800\n"));
    try std.testing.expectEqual(@as(?u32, 7), lastNumber("0-7\n"));
    try std.testing.expectEqual(@as(?u32, 5), lastNumber("0,2-5"));
    try std.testing.expectEqual(@as(?u32, null), parseUint("\n"));
}

test "formatGhz" {
    var b: [16]u8 = undefined;
    try std.testing.expectEqualStrings("4.61 GHz", formatGhz(&b, 4608000));
    try std.testing.expectEqualStrings("3.63 GHz", formatGhz(&b, 3628800));
    try std.testing.expectEqualStrings("1.80 GHz", formatGhz(&b, 1800000));
}
