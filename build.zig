const std = @import("std");

pub fn build(b: *std.Build) void {
    const name: []const u8 = "zBuild";
    const mainPath = b.path("src/main.zig");
    const target = b.graph.host;
    const opt = b.standardOptimizeOption(.{});

    const zLogger_dep = b.dependency("logger", .{});
    const zShell_dep = b.dependency("zshell", .{});
    const zArgParser_dep = b.dependency("argparser", .{});

    const zbuild_mod = b.addModule(
        name,
        .{
            .root_source_file = mainPath,
            .target = target,
            .optimize = opt
        }
    );
    const executable = b.addExecutable(
        .{
            .name = name,
            .root_module = b.createModule(
                .{
                    .root_source_file = mainPath,
                    .target = target,
                    .optimize = opt
                }
            ),
        }
    );

    executable.root_module.addImport(name, zbuild_mod);
    executable.root_module.addImport("zLogger", zLogger_dep.module("logger"));
    executable.root_module.addImport("zShell", zShell_dep.module("zshell"));
    executable.root_module.addImport("zArgParser", zArgParser_dep.module("zargparser"));

    b.installArtifact(executable);

    const unit_tests = b.addTest(
        .{
            .root_module = b.createModule(
                .{
                    .root_source_file = mainPath,
                    .target = target,
                    .optimize = opt,
                }
            ),
        }
    );

    unit_tests.root_module.addImport(name, zbuild_mod);
    unit_tests.root_module.addImport("zLogger", zLogger_dep.module("logger"));
    unit_tests.root_module.addImport("zShell", zShell_dep.module("zshell"));
    unit_tests.root_module.addImport("zArgParser", zArgParser_dep.module("zargparser"));

    const run_unit_tests = b.addRunArtifact(unit_tests);
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&run_unit_tests.step);
}
