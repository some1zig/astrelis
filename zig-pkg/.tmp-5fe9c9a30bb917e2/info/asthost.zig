const std = @import("std");
const pulsar = @import("pulsar");

pub const Device = struct {
    model: ?[]const u8 = null,
    marketingName: ?[]const u8 = null,
};

pub fn detectDevice(io: std.Io, marketOut: *[92]u8, modelOut: *[92]u8) Device {
    var d: Device = .{};
    if (pulsar.readProp(io, "ro.vendor.oplus.market.name", marketOut)) |raw| {
        d.marketingName = raw;
    } else |_| {
        if (pulsar.readProp(io, "ro.vendor.oplus.market.enname", marketOut)) |raw| {
            d.marketingName = raw;
        } else |_| {}
    }
    if (pulsar.readProp(io, "ro.product.model", modelOut)) |raw| {
        d.model = raw;
    } else |_| {
        if (pulsar.readProp(io, "ro.product.name", modelOut)) |raw| {
            d.model = raw;
        } else |_| {}
    }
    return d;
}
