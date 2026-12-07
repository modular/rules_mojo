"""Compile Mojo files into a precompiled object (mojoc) that can be consumed by
other Mojo targets."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@bazel_skylib//rules:common_settings.bzl", "BuildSettingInfo")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("//mojo:providers.bzl", "MojoInfo")
load("//mojo/private:utils.bzl", "MOJO_EXTENSIONS", "collect_mojoinfo", "env_shim_attrs", "format_import", "handle_copt", "is_exec_config", "shim_args")

def _format_include(arg):
    return ["-I", arg.dirname]

def _format_root(arg):
    return arg.dirname

def _format_root_import(ctx):
    package, import_path = ctx
    return ["-I", paths.normalize(paths.join(package, import_path))]

def _count_up_dirs(path):
    # type: (string) -> int
    # We make some assumptions about the import path for simplicity.
    # The grammar is essentially ("." | ".." "/.."*) "/"?
    segments = path.split("/")

    if len(segments) == 1 and segments[0] == ".":
        return 0

    # We allow a trailing slash
    if segments[-1] == "":
        segments.pop()

    for segment in segments:
        if segment != "..":
            fail("invalid import path: {}".format(path))

    return len(segments)

def _mojo_library_implementation(ctx):
    mojo_toolchain = ctx.toolchains["//:toolchain_type"].mojo_toolchain_info
    if ctx.attr.override_toolchain:
        mojo_toolchain = ctx.attr.override_toolchain[platform_common.ToolchainInfo].mojo_toolchain_info

    mojo_precmp_file = ctx.actions.declare_file(ctx.label.name + ".mojoc")
    args = ctx.actions.args()
    args.add("precompile")
    args.add("-strip-file-prefix=.")
    args.add("-o", mojo_precmp_file)

    args.add_all(mojo_toolchain.precompile_copts)
    if not is_exec_config(ctx):
        args.add_all(ctx.attr._mojo_precompile_copts[BuildSettingInfo].value)
    for copt in ctx.attr.copts:
        handle_copt(ctx, copt, args)

    # NOTE: cc deps are not passed to 'mojo precompile', they are only
    # propagated to the compile and link actions of the depending binary.
    import_paths, transitive_mojodeps, _ = collect_mojoinfo(ctx.attr.deps + mojo_toolchain.implicit_deps)

    # Binaries that depend on this already add the implicit deps, so there's
    # two sources. If there's a transition on any of those targets, we can
    # potentially depend on multiple different versions of the same binary.
    # To avoid this, don't get CcInfo from the implicit deps.
    _, _, ccdeps = collect_mojoinfo(ctx.attr.deps)
    root_directory = ctx.files.srcs[0].dirname

    file_args = ctx.actions.args()
    for file in ctx.files.srcs:
        if not file.dirname.startswith(root_directory):
            args.add_all([file], map_each = _format_include)

    up_dirs = _count_up_dirs(ctx.attr.import_path)
    if up_dirs > 0:
        args.add("-namespace")
        package_parts = ctx.label.package.split("/")
        namespace = ".".join(package_parts[len(package_parts) - up_dirs:])
        args.add(namespace)
        args.add_all([(ctx.label.package, ctx.attr.import_path)], map_each = _format_root_import)

    output_group_kwargs = {}
    precompile_outputs = [mojo_precmp_file]
    if ctx.attr._export_fixits[BuildSettingInfo].value:
        fixits_file = ctx.actions.declare_file(ctx.label.name + ".mojo_fixits.yaml")
        precompile_outputs.append(fixits_file)
        output_group_kwargs["mojo_fixits"] = depset([fixits_file])
        args.add("--experimental-export-fixit", fixits_file)

    file_args.add_all(import_paths, map_each = format_import)
    file_args.add_all([ctx.files.srcs[0]], map_each = _format_root)
    ctx.actions.run(
        executable = ctx.executable._env_shim,
        inputs = depset(ctx.files.srcs + ctx.files.additional_compiler_inputs, transitive = [transitive_mojodeps]),
        tools = mojo_toolchain.precompile_tools,
        outputs = precompile_outputs,
        arguments = [shim_args(ctx, mojo_toolchain.mojo, mojo_toolchain.preprocessed_precompile_env), args, file_args],
        mnemonic = "MojoPrecompile",
        progress_message = "%{label} precompiling mojo file",
        env = {
            "MODULAR_CRASH_REPORTING_ENABLED": "false",
            "PATH": "/dev/null",  # Avoid using the host's PATH
            "TEST_TMPDIR": ".",  # Make sure any cache files are written to somewhere bazel will cleanup
        },
        use_default_shell_env = True,
        toolchain = "//:toolchain_type",
        execution_requirements = {
            "supports-path-mapping": "1",
        },
    )

    transitive_runfiles = []
    for target in ctx.attr.data:
        transitive_runfiles.append(target[DefaultInfo].default_runfiles)

    # cc deps may require files at runtime, such as shared libraries, so
    # forward their runfiles to whatever ends up depending on this target.
    for target in ctx.attr.deps:
        if CcInfo in target:
            transitive_runfiles.append(target[DefaultInfo].default_runfiles)

    return [
        DefaultInfo(
            files = depset([mojo_precmp_file]),
            runfiles = ctx.runfiles(ctx.files.data).merge_all(transitive_runfiles),
        ),
        MojoInfo(
            # Passed through as a File + string combo so that it can be path mapped later.
            import_paths = depset(
                [struct(package = mojo_precmp_file, import_path = ctx.attr.import_path)],
                transitive = [import_paths],
            ),
            mojodeps = depset([mojo_precmp_file], transitive = [transitive_mojodeps]),
            ccdeps = ccdeps,
        ),
        OutputGroupInfo(**output_group_kwargs),
    ]

mojo_library = rule(
    implementation = _mojo_library_implementation,
    attrs = {
        "additional_compiler_inputs": attr.label_list(
            allow_files = True,
            doc = """\
Additional files to pass to the compiler command line. Files specified here can
then be used in copts with the $(location) function.
""",
        ),
        "copts": attr.string_list(
            doc = """\
Additional compiler options to pass to the Mojo compiler.

Order of options:
1. copts from mojo_toolchain.precompile_copts
2. copts from //:mojo_precompile_copt (if not building in exec config)
3. copts from this attribute, with $(location) expanded for files in
   additional_compiler_inputs.

NOTE: copts from --mojocopt and mojo_toolchain.copts are not passed to 'mojo
precompile' since it does not accept many flags.
""",
        ),
        "srcs": attr.label_list(
            allow_empty = False,
            allow_files = MOJO_EXTENSIONS,
        ),
        "deps": attr.label_list(
            providers = [[MojoInfo], [CcInfo]],
            doc = """\
Mojo dependencies required to compile this target.

Dependencies providing CcInfo are not used when precompiling this target, they
are propagated to the compile and link actions of the mojo_binary, mojo_test, or
mojo_shared_library that transitively depends on it.
""",
        ),
        "import_path": attr.string(
            doc = """
Path relative to this package where it should be imported from.
Generally something like `.`, `..`, or `../..`.

Note: If anything other than ".", implies a `-namespace`.
""",
            default = ".",
        ),
        "data": attr.label_list(),
        "override_toolchain": attr.label(
            providers = [platform_common.ToolchainInfo],
            doc = """\
A `mojo_toolchain` to compile this target with instead of the resolved one, for
example one with a prebuilt compiler.
""",
        ),
        "_mojo_precompile_copts": attr.label(
            default = Label("//:mojo_precompile_copt"),
        ),
        "_export_fixits": attr.label(
            default = Label("@rules_mojo//:experimental_export_fixits"),
        ),
    } | env_shim_attrs(),
    toolchains = ["//:toolchain_type"],
)
