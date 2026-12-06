//! astsoc: reads an Android system property straight from /dev/__properties__.

const std = @import("std");
const pulsar = @import("pulsar");
const astxml = @import("astxml.zig");

pub const Error = error{
    CannotOpenPropertyInfo,
    CannotMapPropertyInfo,
    UnknownPropertyInfoFormat,
    PropertyNotInTrie,
    ContextOutOfRange,
    ContextNameTooLong,
    CannotOpenContextFile,
    CannotMapContextFile,
    NotAPropArea,
    PropertyNotFound,
};

/// Reads ro.product.cpuinfo via /dev/__properties__ and returns marketing name.
/// SM8850 -> Snapdragon® 8 Elite Gen 5 Mobile Platform
/// Falls back to raw ID if not in XML table.
pub fn getSocName(io: std.Io, out: *[92]u8) Error![]const u8 {
    if (pulsar.readProp(io, "ro.product.oplus.cpuinfo", out)) |raw| {
        return astxml.getCpuInfoName(raw);
    } else |_| {}

    const raw2 = try pulsar.readProp(io, "ro.soc.model", out);
    var clean = raw2;
    if (clean.len > 0 and clean[clean.len - 1] == 'P') clean = clean[0 .. clean.len - 1];
    return astxml.getCpuInfoName(clean);
}
