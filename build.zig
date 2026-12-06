const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // `const stardust = @import("stardust");` resolves to this module.
    const stardust = b.addModule("stardust", .{
        .root_source_file = b.path("lib/stardust/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    // Stardust depends on Pulsar (getProp implementation in Zig).
    const pulsar = b.addModule("pulsar", .{
        .root_source_file = b.path("lib/pulsar/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    stardust.addImport("pulsar", pulsar);
    // 'const caelum = @import("caelum");' resolves to this module.
    const caelum = b.addModule("caelum", .{
        .root_source_file = b.path("lib/caelum/main.zig"),
        .target = target,
        .optimize = optimize,
    });

    caelum.addImport("stardust", stardust);

    const exeMod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .strip = optimize != .debug,
    });
    exeMod.addImport("stardust", stardust);
    exeMod.addImport("caelum", caelum);

    const exe = b.addExecutable(.{
        .name = "astrelis",
        .root_module = exeMod,
    });
    b.installArtifact(exe);

    const run = b.addRunArtifact(exe);
    run.step.dependOn(b.getInstallStep());
    // if (b.args) |args| run.addArgs(args);
    const runStep = b.step("run", "Run astrelis");
    runStep.dependOn(&run.step);
    //const tool_run = b.addSystemCommand(&.{"cp"});
    //tool_run.addArgs(&.{b.fmt("./zig-out/bin/{s} .", .{exe.name})});

    const tests = b.addTest(.{ .root_module = stardust });
    const runTests = b.addRunArtifact(tests);
    const testStep = b.step("test", "Run stardust tests");
    testStep.dependOn(&runTests.step);
}
