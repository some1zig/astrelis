const stardust = @import("stardust");
const caelum = @import("caelum");
const std = @import("std");
const nyx = @import("nyx");

const astrelisLogo = @embedFile("artix.txt");

const C_RESET: []const u8 = "\x1b[0m";
const CYAN: []const u8 = "\x1b[36m";

fn makeBar(buf: *[15]u8, percent: u64) []const u8 {
    const filled = @min(5, (percent + 10) / 20);
    var idx: usize = 0;
    for (0..5) |i| {
        const ch = if (i < filled) "━" else "─";
        @memcpy(buf[idx .. idx + 3], ch);
        idx += 3;
    }
    return buf[0..idx];
}

pub fn main(init: std.process.Init) !void {
    var allocBuf: [16 * 1024]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&allocBuf);
    const allocator = fba.allocator();
    _ = stardust.init(init);
    var vendorBuf: [92]u8 = undefined;
    const vendor = try nyx.readProp("ro.product.brand", &vendorBuf);
    var exeOut: [std.fs.max_path_bytes]u8 = undefined;
    const sdSocName = stardust.detectSystemOnChipString() orelse "unknown";
    const sdGraphicsName = stardust.detectGraphicsNameString() orelse "Integrated Graphics";
    const sdName = stardust.detectUsernameString() orelse return error.NameNotDetected;
    const sdHost = stardust.detectHostnameString() orelse return error.HostNotDetected;
    const sdDeviceModel = stardust.detectDeviceModelString();
    const sdDeviceMarketting = stardust.detectDeviceMarketingString();
    const sdRomString = stardust.detectRomNameString() orelse "Android";
    const sdRomVersion = stardust.detectRomVersionInt() orelse 0;
    const sdKernel = stardust.detectKernelReleaseString() orelse "Generic Linux";
    const sdUptimeSecs = stardust.detectUptimeSeconds() orelse 0;
    const sdUptimeDays = sdUptimeSecs / 86400;
    const sdUptimeHours = (sdUptimeSecs % 86400) / 3600;
    const sdUptimeMins = (sdUptimeSecs % 3600) / 60;
    const sdShellString = stardust.DetectShellNameString(&exeOut) orelse "/system/bin/sh";
    const sdShellVersion = stardust.DetectShellVersionString(&exeOut) orelse "x.x.x";

    const sdTotalMem = stardust.detectTotalMemory() orelse 0;
    const sdUsedMemory = stardust.detectUsedMemory() orelse 0;
    const sdTerminal = stardust.detectTerminalNameString() orelse "/dev/tty";
    const sdTerminalVersion = stardust.detectTerminalVersionString() orelse "x.x.x";
    const sdStorage = stardust.detectDiskUsage("/storage/emulated/0").?;
    var info = caelum.Info{};
    info.addFmt("{s}{s}{s}{s}{s}{s}{s}", .{ CYAN, sdName, C_RESET, "@", CYAN, sdHost, C_RESET });
    const dashes = try allocator.alloc(u8, (sdName.len + sdHost.len) + 1);
    @memset(dashes, '-');
    info.add(dashes);
    info.addLabeledFmt(
        CYAN ++ "ROM" ++ C_RESET,
        " ->",
        "{s} {d} [{s}{s}{s}]",
        .{ sdRomString, sdRomVersion, CYAN, vendor, C_RESET },
    );
    if (sdDeviceMarketting != null and sdDeviceModel != null) {
        info.addLabeledFmt(CYAN ++ "Device" ++ C_RESET, " ->", "{s} [{s}{s}{s}]", .{ sdDeviceMarketting orelse "Generic Device", CYAN, sdDeviceModel orelse "Generic Model", C_RESET });
    } else {
        // so, not both of them were detected.
        // lets check which one was.
        if (sdDeviceModel != null) {
            // sdDeviceModel, print it.
            // This is expected on devices that arent OnePlus.
            // Because asthost only detects the oplus prop for marketting name.
            info.addLabeledFmt(CYAN ++ "Device" ++ C_RESET, " ->", "{s}{s}{s}", .{ CYAN, sdDeviceModel orelse "Generic Model", C_RESET });
        } else if (sdDeviceMarketting != null) {
            // This is weird, MarkettingName detected but Model name not???
            // i guess, anything can happened..
            info.addLabeled(CYAN ++ "Device" ++ C_RESET, " ->", sdDeviceMarketting orelse "Generic Device");
        }
    }
    info.addLabeledFmt(
        CYAN ++ "Kernel" ++ C_RESET,
        " ->",
        "{s}",
        .{sdKernel},
    );
    if (sdUptimeDays > 0) {
        info.addLabeledFmt(CYAN ++ "Uptime" ++ C_RESET, " ->", "{d} Days, {d} Hours, {d} Minutes", .{ sdUptimeDays, sdUptimeHours, sdUptimeMins });
    } else if (sdUptimeHours > 0) {
        info.addLabeledFmt(CYAN ++ "Uptime" ++ C_RESET, " ->", "{d} Hours, {d} Minutes", .{ sdUptimeHours, sdUptimeMins });
    } else {
        info.addLabeledFmt(CYAN ++ "Uptime" ++ C_RESET, " ->", "{d} Minutes", .{sdUptimeMins});
    }
    if (stardust.detectPackagesCount()) |pkgs| {
        if (pkgs.dpkg) |d| {
            if (pkgs.pacman) |p| {
                info.addLabeledFmt(CYAN ++ "Packages" ++ C_RESET, " ->", "{d} [{s}dpkg{s}], {d} [{s}pacman{s}]", .{ d, CYAN, C_RESET, p, CYAN, C_RESET });
            } else {
                info.addLabeledFmt(CYAN ++ "Packages" ++ C_RESET, " ->", "{d} [{s}dpkg{s}]", .{ d, CYAN, C_RESET });
            }
        } else if (pkgs.pacman) |p| {
            info.addLabeledFmt(CYAN ++ "Packages" ++ C_RESET, " ->", "{d} [{s}pacman{s}]", .{ p, CYAN, C_RESET });
        }
    }
    if (sdShellString.len != 0) {
        info.addLabeledFmt(CYAN ++ "Shell" ++ C_RESET, " ->", "{s} {s}", .{ sdShellString, sdShellVersion });
    }
    info.addLabeledFmt(CYAN ++ "Processor" ++ C_RESET, " ->", "{s}", .{sdSocName});
    info.addLabeledFmt(CYAN ++ "Graphics" ++ C_RESET, " ->", "{s} [{s}Integrated{s}]", .{ sdGraphicsName, CYAN, C_RESET });
    info.addLabeledFmt(CYAN ++ "Terminal" ++ C_RESET, " ->", "{s} {s}", .{ sdTerminal, sdTerminalVersion });
    const sdMemPercent = if (sdTotalMem > 0) (sdUsedMemory * 100) / sdTotalMem else 0;
    var memBarBuf: [15]u8 = undefined;
    const memBar = makeBar(&memBarBuf, sdMemPercent);
    info.addLabeledFmt(CYAN ++ "Memory" ++ C_RESET, " ->", "{d:.2} GiB / {d:.2} GiB [{s}{s}{s}] [{s}{d}%{s}]", .{
        @as(f64, @floatFromInt(sdUsedMemory)) / 1_073_741_824.0,
        @as(f64, @floatFromInt(sdTotalMem)) / 1_073_741_824.0,
        CYAN,
        memBar,
        C_RESET,
        CYAN,
        sdMemPercent,
        C_RESET,
    });
    const sdStorageGb = sdStorage.toGb();
    const sdStoragePercent = if (sdStorageGb.totalGb > 0) (sdStorageGb.usedGb * 100) / sdStorageGb.totalGb else 0;
    var storageBarBuf: [15]u8 = undefined;
    const storageBar = makeBar(&storageBarBuf, sdStoragePercent);
    // ik its supposed to be /storage/emulated/0 but who cares lowk.
    info.addLabeledFmt(CYAN ++ "Storage" ++ C_RESET, " ->", "{d} GiB / {d} GiB [{s}{s}{s}] [{s}{d}%{s}] - [{s}/{s}]", .{ sdStorageGb.usedGb, sdStorageGb.totalGb, CYAN, storageBar, C_RESET, CYAN, sdStoragePercent, C_RESET, CYAN, C_RESET });
    info.add(dashes);
    info.addColors(.circle, false);
    caelum.writeLogoWithInfo(astrelisLogo, info.slice());
}
