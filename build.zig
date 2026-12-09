const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const stardustDep = b.dependency("stardust", .{
        .target = target,
        .optimize = optimize,
    });
    const stardust = stardustDep.module("stardust");

    const nyxDep = b.dependency("nyx", .{
        .target = target,
        .optimize = optimize,
    });
    const nyx = nyxDep.module("nyx");

    const caelumDep = b.dependency("caelum", .{
        .target = target,
        .optimize = optimize,
    });
    const caelum = caelumDep.module("caelum");

    const exeMod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .strip = optimize != .debug,
    });
    exeMod.addImport("stardust", stardust);
    exeMod.addImport("caelum", caelum);
    exeMod.addImport("nyx", nyx);

    const exe = b.addExecutable(.{
        .name = "astrelis",
        .root_module = exeMod,
    });
    b.installArtifact(exe);

    const run = b.addRunArtifact(exe);
    run.step.dependOn(b.getInstallStep());
    const runStep = b.step("run", "Run astrelis");
    runStep.dependOn(&run.step);

    const tests = b.addTest(.{ .root_module = stardust });
    const runTests = b.addRunArtifact(tests);
    const testStep = b.step("test", "Run stardust tests");
    testStep.dependOn(&runTests.step);
}
