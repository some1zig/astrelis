const stardust = @import("stardust");
const caelum = @import("caelum");
const std = @import("std");

const astrelisLogo = @embedFile("astrelisLogo.txt");

const C_RESET: []const u8 = "\x1b[0m";
const C_COSMIC: []const u8 = "\x1b[38;2;160;185;248m";

pub fn main(init: std.process.Init) !void {
    const smpAlloc = std.heap.smp_allocator;
    var arena = std.heap.ArenaAllocator.init(smpAlloc);
    const allocator = arena.allocator();
    _ = stardust.init(init);
    const sdSocName = stardust.detectProcessorString() orelse "unknown";
    const sdName = stardust.detectUsername() orelse return error.NameNotDetected;
    const sdHost = stardust.detectHostname() orelse return error.HostNotDetected;
    const sdDeviceModel = stardust.detectDeviceModelString();
    const sdDeviceMarketting = stardust.detectDeviceMarketingString();
    const sdRomString = stardust.detectRomString() orelse "Android";
    const sdRomVersion = stardust.detectRomVersion() orelse 0;
    const sdKernel = stardust.detectKernelReleaseString() orelse "Generic Linux";
    const sdUptimeSecs = stardust.detectUptimeSeconds() orelse 0;
    const sdUptimeDays = sdUptimeSecs / 86400;
    const sdUptimeHours = (sdUptimeSecs % 86400) / 3600;
    const sdUptimeMins = (sdUptimeSecs % 3600) / 60;
    const sdShellString = stardust.detectShellString() orelse null;
    var info = caelum.Info{};
    info.addFmt("{s}{s}{s}{s}{s}{s}{s}", .{ C_COSMIC, sdName, C_RESET, "@", C_COSMIC, sdHost, C_RESET });
    const dashes = try allocator.alloc(u8, (sdName.len + sdHost.len) + 1);
    @memset(dashes, '-');
    info.add(dashes);
    info.addLabeledFmt(
        C_COSMIC ++ "ROM" ++ C_RESET,
        " ->",
        "{s} {d}",
        .{ sdRomString, sdRomVersion },
    );
    if (sdDeviceMarketting != null and sdDeviceModel != null) {
        info.addLabeledFmt(C_COSMIC ++ "Device" ++ C_RESET, " ->", "{s} [{s}]", .{ sdDeviceMarketting orelse "Generic Device", sdDeviceModel orelse "Generic Model" });
    } else {
        // so, not both of them were detected.
        // lets check which one was.
        if (sdDeviceModel != null) {
            // sdDeviceModel, print it.
            // This is expected on devices that arent OnePlus.
            // Because asthost only detects the oplus prop for marketting name.
            info.addLabeled("Device", " ->", sdDeviceModel orelse "Generic Model");
        } else if (sdDeviceMarketting != null) {
            // This is weird, MarkettingName detected but Model name not???
            // i guess, anything can happened..
            info.addLabeled("Device", " ->", sdDeviceMarketting orelse "Generic Device");
        }
    }
    info.addLabeledFmt(
        C_COSMIC ++ "Kernel" ++ C_RESET,
        " ->",
        "{s}",
        .{sdKernel},
    );
    info.addLabeledFmt(C_COSMIC ++ "Uptime" ++ C_RESET, " ->", "{d} Days, {d} Hours, {d} Minutes", .{ sdUptimeDays, sdUptimeHours, sdUptimeMins });
    if (stardust.detectPackagesCount()) |pkgs| {
        if (pkgs.dpkg) |d| {
            if (pkgs.pacman) |p| {
                info.addLabeledFmt(C_COSMIC ++ "Packages" ++ C_RESET, " ->", "{d} (dpkg), {d} (pacman)", .{ d, p });
            } else {
                info.addLabeledFmt(C_COSMIC ++ "Packages" ++ C_RESET, " ->", "{d} (dpkg)", .{d});
            }
        } else if (pkgs.pacman) |p| {
            info.addLabeledFmt(C_COSMIC ++ "Packages" ++ C_RESET, " ->", "{d} (pacman)", .{p});
        }
    }
    info.addLabeledFmt(C_COSMIC ++ "Shell" ++ C_RESET, " ->", "{s}", .{sdShellString orelse "/bin/sh"});
    info.addLabeledFmt(C_COSMIC ++ "Processor" ++ C_RESET, " ->", "{s}", .{sdSocName});

    caelum.writeLogoWithInfo(astrelisLogo, info.slice());
}
