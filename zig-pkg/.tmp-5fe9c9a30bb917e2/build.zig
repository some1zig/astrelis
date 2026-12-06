const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const pulsar = b.addModule("pulsar", .{
        .root_source_file = b.path("../pulsar/main.zig"),
        .target = target,
        .optimize = optimize,
    });

    const stardust = b.addModule("stardust", .{
        .root_source_file = b.path("main.zig"),
        .target = target,
        .optimize = optimize,
    });
    stardust.addImport("pulsar", pulsar);

    const tests = b.addTest(.{ .root_module = stardust });
    const runTests = b.addRunArtifact(tests);
    const testStep = b.step("test", "Run stardust tests");
    testStep.dependOn(&runTests.step);
}
