// astrom: ROM detection from Android properties.

const std = @import("std");
const pulsar = @import("pulsar");

pub const Rom = struct {
    name: ?[]const u8 = null,
    version: ?[]const u8 = null,
};

fn trimZeros(version: []const u8) []const u8 {
    var result = version;
    while (result.len > 2 and result[result.len - 2] == '.' and result[result.len - 1] == '0') {
        result = result[0 .. result.len - 2];
    }
    return result;
}

pub fn detect(io: std.Io, buf: *[92]u8) Rom {
    const raw = pulsar.readProp(io, "ro.build.version.oplusrom.display", buf) catch {
        // TEMP DEBUG
        //std.debug.print("oplusrom.display error: {s}\n", .{@errorName(e)});
        return .{};
    };
    //std.debug.print("oplusrom.display raw: '{s}' len={d}\n", .{ raw, raw.len });
    const ver = trimZeros(raw);
    //std.debug.print("trimmed: '{s}' len={d}\n", .{ ver, ver.len });
    if (ver.len > 0) return .{ .name = "ColorOS", .version = ver };
    return .{};
}
