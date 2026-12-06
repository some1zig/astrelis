//! stardust: hardware detection engine.
//!
//! Call stardust.init(io) once at startup. After that, each fetchX() returns
//! the raw value, or null when it can't be detected (or init was never called).
//! Sizes are in bytes, frequencies in kHz. Frontends do the formatting.

const std = @import("std");

pub const astsoc = @import("info/astsoc.zig");
pub const astmem = @import("sys/astmem.zig");
pub const astcores = @import("sys/astcores.zig");
pub const astout = @import("core/astout.zig");
pub const astname = @import("sys/astname.zig");
pub const astxml = @import("info/astxml.zig");
pub const asthost = @import("info/asthost.zig");
pub const astkernel = @import("info/astkernel.zig");
pub const astrom = @import("info/astrom.zig");
pub const asttime = @import("info/asttime.zig");
pub const astpkg = @import("info/astpkg.zig");

var ioHandle: ?std.Io = null;
var initHandle: ?std.process.Init = null;
var modelBuf: [92]u8 = undefined;
var marketBuf: [92]u8 = undefined;
var hostnameBuf: [std.posix.HOST_NAME_MAX]u8 = undefined;
var kernelBuf: [64]u8 = undefined;
var romBuf: [92]u8 = undefined;

pub fn init(i: std.process.Init) void {
    ioHandle = i.io;
    initHandle = i;
}

/// Marketing name if known ("Snapdragon 8 Elite Gen 5"), else the raw ID.
/// The string is stored in static memory, valid until the next call.
// We always return Optionals.
pub fn detectProcessorString() ?[]const u8 {
    const io = ioHandle orelse return null;
    const S = struct {
        var buf: [92]u8 = undefined;
    };
    const processor = astsoc.getSocName(io, &S.buf) catch return null;
    return processor;
}

// The Username if known, this only checks the env var "$USER" so,
// its quite fragile.
// but its good enough.
pub fn detectUsername() ?[]const u8 {
    const envInit = initHandle orelse return null;
    return astname.detectUser(envInit);
}
// Init the device struct
fn detectDevice() asthost.Device {
    const io = ioHandle orelse return .{};
    return asthost.detectDevice(io, &marketBuf, &modelBuf);
}

// This gets the device name (Model, like OPD2514).
pub fn detectDeviceModelString() ?[]const u8 {
    return detectDevice().model orelse null;
}
// This gets the device name (Marketting, like OnePlus Pad 4).
pub fn detectDeviceMarketingString() ?[]const u8 {
    return detectDevice().marketingName orelse null;
}

// This just returns the kernel release string.
pub fn detectKernelReleaseString() ?[]const u8 {
    return astkernel.getKernelRelease(&kernelBuf);
}

// Uptime
pub fn detectUptimeSeconds() ?u64 {
    return asttime.detect();
}

/// ROM name and version, e.g. "ColorOS 17"
fn detectRom() astrom.Rom {
    const io = ioHandle orelse return .{};
    return astrom.detect(io, &romBuf);
}
pub fn detectRomString() ?[]const u8 {
    return detectRom().name orelse null;
}
pub fn detectRomVersion() ?usize {
    return std.fmt.parseInt(usize, detectRom().version orelse "", 10) catch return null;
}

// Detects packages, only dpkg and Pacman for now.
pub fn detectPackagesCount() ?astpkg.Pkgs {
    const io = ioHandle orelse return null;
    return astpkg.detect(io);
}

// Hostname/Nodename if known, this internally uses,
// 'std.posix.gethostname()'
// requires a buffer
pub fn detectHostname() ?[]const u8 {
    return astname.detectHost(&hostnameBuf);
}

/// Total core count.
pub fn detectTotalCoreCount() ?u32 {
    const io = ioHandle orelse return null;
    const cpu = astcores.detect(io) orelse return null;
    return cpu.totalCores();
}
/// Cores grouped by max frequency (highest first), e.g. 2 @ 4608000 + 6 @ 3628800.
pub fn detectClusters() ?astcores.Cpu {
    const io = ioHandle orelse return null;
    return astcores.detect(io);
}
/// Everything from /proc/meminfo in one read.
fn detectMemoryStruct() ?astmem.Memory {
    const io = ioHandle orelse return null;
    return astmem.detect(io);
}
pub fn detectTotalMem() ?u64 {
    const m = detectMemoryStruct() orelse return null;
    return m.total;
}
pub fn detectAvailableMem() ?u64 {
    const m = detectMemoryStruct() orelse return null;
    return m.availableBytes();
}
pub fn detectUsedMem() ?u64 {
    const m = detectMemoryStruct() orelse return null;
    return m.used();
}

pub fn detectShellString() ?[]const u8 {
    const i = initHandle orelse return null;
    return i.environ_map.get("SHELL") orelse null;
}

// Files only run their tests if something references them.
test {
    _ = @import("sys/astfs.zig");
    _ = @import("pulsar");
    _ = @import("info/astsoc.zig");
    _ = @import("sys/astmem.zig");
    _ = @import("sys/astcores.zig");
    _ = @import("core/astout.zig");
}
