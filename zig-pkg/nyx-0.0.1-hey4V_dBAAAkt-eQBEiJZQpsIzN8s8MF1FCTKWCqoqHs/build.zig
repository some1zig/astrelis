const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const nyx = b.addModule("nyx", .{
        .root_source_file = b.path("main.zig"),
        .target = target,
        .optimize = optimize,
    });

    const tests = b.addTest(.{ .root_module = nyx });
    const runTests = b.addRunArtifact(tests);
    const testStep = b.step("test", "Run nyx tests");
    testStep.dependOn(&runTests.step);
}
