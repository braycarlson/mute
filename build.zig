const std = @import("std");

const assert = std.debug.assert;

const Artifact = struct {
    name: []const u8,
    root: []const u8,
};

const Context = struct {
    builder: *std.Build,
    filters: []const []const u8,
    optimize: std.lang.Optimize,
    steps: Steps,
    target: std.Build.ResolvedTarget,
};

const Steps = struct {
    check: *std.Build.Step,
    continuous_integration: *std.Build.Step,
    run: *std.Build.Step,
    test_all: *std.Build.Step,
    test_fake: *std.Build.Step,
    test_format: *std.Build.Step,
    test_unit: *std.Build.Step,
};

const artifact_deafen: Artifact = .{ .name = "deafen", .root = "src/deafen.zig" };
const artifact_fake_tests: Artifact = .{ .name = "fake_tests", .root = "src/fake_tests.zig" };
const artifact_mute: Artifact = .{ .name = "mute", .root = "src/mute.zig" };
const artifact_unit_tests: Artifact = .{ .name = "unit_tests", .root = "src/unit_tests.zig" };

const assets = [_][]const u8{
    "atlas_bold_small.a8",
    "atlas_regular_large.a8",
    "atlas_regular_small.a8",
    "deafen.rgba",
    "mute.rgba",
    "undeafen.rgba",
    "unmute.rgba",
};

const dependencies = [_][]const u8{ "arc", "kalymma", "mantra", "nimble", "toml", "umbra" };
const format_paths = [_][]const u8{ "build.zig", "src" };

const supported_targets = [_]std.Target.Query{
    .{ .cpu_arch = .x86_64, .os_tag = .linux, .abi = .gnu },
    .{ .cpu_arch = .x86_64, .os_tag = .windows, .abi = .gnu },
};

comptime {
    assert(assets.len == 7);
    assert(dependencies.len == 6);
    assert(format_paths.len == 2);
    assert(supported_targets.len == 2);
}

pub fn build(builder: *std.Build) void {
    assert(builder.graph.host.result.ptrBitWidth() == 64);

    const filters = builder.option(
        []const []const u8,
        "test-filter",
        "Skip tests that do not match any filter",
    ) orelse &.{};

    const context = Context{
        .builder = builder,
        .filters = filters,
        .optimize = builder.standardOptimizeOption(.{ .preferred_optimize_mode = null }),
        .steps = steps_declare(builder),
        .target = builder.standardTargetOptions(.{ .whitelist = null, .default_target = .{} }),
    };

    add_check(&context);
    add_fake_tests(&context);
    add_format(&context);
    add_run(&context);
    add_unit_tests(&context);

    context.steps.continuous_integration.dependOn(context.steps.check);
    context.steps.continuous_integration.dependOn(context.steps.test_all);
}

fn steps_declare(builder: *std.Build) Steps {
    assert(builder.graph.host.result.ptrBitWidth() == 64);

    const result = Steps{
        .check = builder.step("check", "Compile every artifact for Linux and Windows"),
        .continuous_integration = builder.step("ci", "Run every check and test"),
        .run = builder.step("run", "Build and run the application"),
        .test_all = builder.step("test", "Run every test suite and the format check"),
        .test_fake = builder.step("test:fake", "Run the end to end tests against the fake backend"),
        .test_format = builder.step("test:fmt", "Check that every source file is formatted"),
        .test_unit = builder.step("test:unit", "Run the unit tests and the tidy check"),
    };

    assert(result.check != result.test_all);
    assert(result.test_fake != result.test_unit);

    return result;
}

fn module(
    context: *const Context,
    target: std.Build.ResolvedTarget,
    artifact: *const Artifact,
) *std.Build.Module {
    assert(target.result.ptrBitWidth() == 64);
    assert(std.mem.startsWith(u8, artifact.root, "src/"));
    assert(std.mem.endsWith(u8, artifact.root, ".zig"));

    const builder = context.builder;

    const result = builder.createModule(.{
        .root_source_file = builder.path(artifact.root),
        .target = target,
        .optimize = context.optimize,
    });

    for (dependencies) |name| {
        const dependency = builder.dependency(name, .{
            .target = target,
            .optimize = context.optimize,
        });

        result.addImport(name, dependency.module(name));
    }

    for (assets) |name| {
        const asset = builder.path(builder.fmt("assets/{s}", .{name}));

        result.addAnonymousImport(name, .{ .root_source_file = asset });
    }

    return result;
}

fn executable(
    context: *const Context,
    target: std.Build.ResolvedTarget,
    artifact: *const Artifact,
) *std.Build.Step.Compile {
    assert(target.result.ptrBitWidth() == 64);
    assert(artifact.name.len > 0);

    const builder = context.builder;

    const result = builder.addExecutable(.{
        .name = artifact.name,
        .root_module = module(context, target, artifact),
    });

    if (target.result.os.tag == .windows) {
        result.subsystem = .windows;

        result.root_module.addWin32ResourceFile(.{
            .file = builder.path(builder.fmt("{s}.rc", .{artifact.name})),
            .flags = &.{},
            .include_paths = &.{},
        });
    }

    return result;
}

fn tests(
    context: *const Context,
    target: std.Build.ResolvedTarget,
    artifact: *const Artifact,
) *std.Build.Step.Compile {
    assert(target.result.ptrBitWidth() == 64);
    assert(context.filters.len < 64);
    assert(std.mem.endsWith(u8, artifact.root, "_tests.zig"));

    return context.builder.addTest(.{
        .name = artifact.name,
        .root_module = module(context, target, artifact),
        .filters = context.filters,
    });
}

fn add_check(context: *const Context) void {
    assert(supported_targets.len > 0);
    assert(context.steps.check != context.steps.test_all);

    for (supported_targets) |query| {
        const resolved = context.builder.resolveTargetQuery(query);

        context.steps.check.dependOn(&executable(context, resolved, &artifact_deafen).step);
        context.steps.check.dependOn(&executable(context, resolved, &artifact_mute).step);
        context.steps.check.dependOn(&tests(context, resolved, &artifact_fake_tests).step);
        context.steps.check.dependOn(&tests(context, resolved, &artifact_unit_tests).step);
    }
}

fn add_fake_tests(context: *const Context) void {
    assert(context.steps.test_fake != context.steps.test_all);
    assert(artifact_fake_tests.root.len > 0);

    const suite = tests(context, context.target, &artifact_fake_tests);
    const run = context.builder.addRunArtifact(suite);

    context.steps.test_fake.dependOn(&run.step);
    context.steps.test_all.dependOn(&run.step);
}

fn add_format(context: *const Context) void {
    assert(format_paths.len > 0);
    assert(context.steps.test_format != context.steps.test_all);

    const format = context.builder.addFmt(.{
        .paths = context.builder.pathList(&format_paths),
        .check = true,
    });

    context.steps.test_format.dependOn(&format.step);
    context.steps.test_all.dependOn(&format.step);
}

fn add_run(context: *const Context) void {
    assert(context.steps.run != context.steps.check);
    assert(artifact_mute.root.len > 0);

    const deafen = executable(context, context.target, &artifact_deafen);
    const mute = executable(context, context.target, &artifact_mute);
    const run = context.builder.addRunArtifact(mute);

    context.builder.installArtifact(deafen);
    context.builder.installArtifact(mute);
    run.step.dependOn(context.builder.getInstallStep());

    context.steps.run.dependOn(&run.step);
}

fn add_unit_tests(context: *const Context) void {
    assert(context.steps.test_unit != context.steps.test_all);
    assert(artifact_unit_tests.root.len > 0);

    const suite = tests(context, context.target, &artifact_unit_tests);
    const run = context.builder.addRunArtifact(suite);

    run.setCwd(context.builder.path("."));
    run.has_side_effects = true;

    context.steps.test_unit.dependOn(&run.step);
    context.steps.test_all.dependOn(&run.step);
}
