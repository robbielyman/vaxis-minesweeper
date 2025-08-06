const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const module = b.addModule("minesweeper", .{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });

    const vaxis = b.dependency("vaxis", .{
        .target = target,
        .optimize = optimize,
    });
    module.addImport("vaxis", vaxis.module("vaxis"));

    const exe = b.addExecutable(.{
        .name = "minesweeper",
        .root_module = module,
    });
    b.installArtifact(exe);

    const tests = b.addTest(.{
        .root_module = module,
    });

    const run_step = b.step("run", "run the executable");
    const run_the_thing = b.addRunArtifact(exe);
    run_step.dependOn(&run_the_thing.step);

    const test_step = b.step("test", "test the game");
    const test_the_thing = b.addRunArtifact(tests);
    test_step.dependOn(&test_the_thing.step);
}
