"""mojo_binary and mojo_test rule definitions."""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@bazel_skylib//rules:common_settings.bzl", "BuildSettingInfo")
load("@build_bazel_rules_android//:link_hack.bzl", "link_hack")  # See link_hack.bzl for details
load("@rules_cc//cc:find_cc_toolchain.bzl", "find_cc_toolchain", "use_cc_toolchain")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("@rules_cc//cc/common:cc_shared_library_info.bzl", "CcSharedLibraryInfo")
load("@rules_python//python:py_info.bzl", "PyInfo")
load("//mojo:providers.bzl", "MojoInfo")
load(":transitions.bzl", "python_version_transition")
load(":utils.bzl", "MOJO_EXTENSIONS", "collect_mojoinfo", "env_shim_attrs", "format_import", "handle_copt", "is_exec_config", "resolve_env", "shim_args")

_PYTHON_TOOLCHAIN_TYPE = "@rules_python//python:toolchain_type"
_PYTHON_CC_TOOLCHAIN_TYPE = "@rules_python//python/cc:toolchain_type"
_ATTRS = {
    "srcs": attr.label_list(
        allow_files = MOJO_EXTENSIONS,
    ),
    "main": attr.label(
        allow_single_file = MOJO_EXTENSIONS,
        doc = "The main Mojo source file for the target, used to disambiguate when multiple files are passed to srcs.",
    ),
    "copts": attr.string_list(),
    "deps": attr.label_list(
        providers = [[CcInfo], [MojoInfo], [PyInfo]],
    ),
    "data": attr.label_list(allow_files = True),
    "enable_assertions": attr.bool(default = True),
    "override_toolchain": attr.label(
        providers = [platform_common.ToolchainInfo],
        doc = """\
A `mojo_toolchain` to build and run this target with instead of the resolved
one, for example one with a prebuilt compiler and runtime.
""",
    ),
    "env": attr.string_dict(),
    "linkopts": attr.string_list(
        doc = "Additional options to pass to the linker.",
    ),
    "python_version": attr.string(
        doc = "The version of Python to use for this target and all its dependencies.",
    ),
    "additional_compiler_inputs": attr.label_list(
        allow_files = True,
        doc = """\
Additional files to pass to the compiler command line. Files specified here can
then be used in copts with the $(execpath) function.
""",
    ),
    "_mojo_copts": attr.label(
        default = Label("//:mojo_copt"),
    ),
    "_link_extra_lib": attr.label(
        default = "@bazel_tools//tools/cpp:link_extra_lib",
        providers = [CcInfo],
        doc = """\
Pull in extra libraries passed with @bazel_tools//tools/cpp:link_extra_lib.
This is useful for shared sanitizer libraries which need to have rpaths added
by bazel.
""",
    ),
    "_export_fixits": attr.label(
        default = Label("@rules_mojo//:experimental_export_fixits"),
    ),
} | env_shim_attrs("mojo_compile")

_TOOLCHAINS = use_cc_toolchain() + [
    _PYTHON_TOOLCHAIN_TYPE,
    _PYTHON_CC_TOOLCHAIN_TYPE,
]

_EXEC_GROUPS = {
    "mojo_compile": exec_group(toolchains = ["//:toolchain_type"]),
}

def _find_main(name, srcs, main):
    """Finds the main source file from the list of srcs and the main attribute."""
    if main:
        if main not in srcs:
            fail("Main file not found in srcs. Please add '{}' to 'srcs'.".format(main.path))
        return main

    if len(srcs) == 1:
        return srcs[0]

    files_matching_name = []
    main_files = []
    for src in srcs:
        filename_without_extension = paths.split_extension(src.basename)[0]
        if filename_without_extension == name:
            files_matching_name.append(src)
        if filename_without_extension == "main":
            main_files.append(src)
    if len(files_matching_name) == 1:
        return files_matching_name[0]
    if len(main_files) == 1:
        return main_files[0]

    fail("Multiple Mojo files provided, but no main file specified. Please set 'main = \"foo.mojo\"' to disambiguate.")

def _format_include(arg):
    return ["-I", arg.dirname]

def _find_libpython(ctx):
    # type: (ctx) -> File
    # https://github.com/bazelbuild/rules_python/issues/2262
    py_cc_toolchain = ctx.toolchains[_PYTHON_CC_TOOLCHAIN_TYPE].py_cc_toolchain
    py_linking_context = py_cc_toolchain.libs.providers_map["CcInfo"].linking_context

    # For some reason, the `.so.1.0` file resolves, the plain `.so` does not.
    # Prefer it if found, just look for the longest basename. There's probably more to this.
    result = None  # type: File | None
    for input in py_linking_context.linker_inputs.to_list():
        for lib in input.libraries:
            file = lib.resolved_symlink_dynamic_library
            if file.basename.startswith("libpython"):
                if not result or len(file.basename) > len(result.basename):
                    result = file

    if not result:
        fail("failed to find libpython, please report this at https://github.com/modular/rules_mojo/issues")

    return result

def _mojo_binary_test_implementation(ctx, *, shared_library = False):
    cc_toolchain = find_cc_toolchain(ctx)
    mojo_toolchain = ctx.exec_groups["mojo_compile"].toolchains["//:toolchain_type"].mojo_toolchain_info
    if ctx.attr.override_toolchain:
        mojo_toolchain = ctx.attr.override_toolchain[platform_common.ToolchainInfo].mojo_toolchain_info
    py_toolchain = ctx.toolchains[_PYTHON_TOOLCHAIN_TYPE]

    object_file = ctx.actions.declare_file(ctx.label.name + ".lo")
    args = ctx.actions.args()
    args.add("build")
    args.add("-strip-file-prefix=.")
    args.add("--emit", "object")
    args.add("-o", object_file)
    args.add("--lld-path", mojo_toolchain.lld)

    main = _find_main(ctx.label.name, ctx.files.srcs, ctx.file.main)
    args.add(main)
    root_directory = main.dirname
    for file in ctx.files.srcs:
        if not file.dirname.startswith(root_directory):
            args.add_all([file], map_each = _format_include)

    all_deps = ctx.attr.deps + mojo_toolchain.implicit_deps + ([ctx.attr._link_extra_lib] if ctx.attr._link_extra_lib else [])
    transitive_includes, transitive_mojodeps, ccdeps = collect_mojoinfo(all_deps)
    args.add_all(transitive_includes, map_each = format_import)

    # NOTE: Argument order:
    # 1. Basic functional arguments
    # 2. Mojo toolchain arguments
    # 3. --mojocopt arguments
    # 4. copts = [] arguments
    # 5. Attribute enabled arguments
    args.add_all(mojo_toolchain.copts)

    # Ignore default mojo flags for exec built binaries
    if not is_exec_config(ctx):
        args.add_all(ctx.attr._mojo_copts[BuildSettingInfo].value)
    for copt in ctx.attr.copts:
        handle_copt(ctx, copt, args)

    if ctx.attr.enable_assertions:
        args.add("-D", "ASSERT=all")

    output_group_kwargs = {}
    compile_outputs = [object_file]
    if ctx.attr._export_fixits[BuildSettingInfo].value:
        fixits_file = ctx.actions.declare_file(ctx.label.name + ".mojo_fixits.yaml")
        compile_outputs.append(fixits_file)
        output_group_kwargs["mojo_fixits"] = depset([fixits_file])
        args.add("--experimental-export-fixit", fixits_file)

    ctx.actions.run(
        executable = ctx.executable._env_shim,
        tools = mojo_toolchain.build_tools,
        inputs = depset(ctx.files.srcs + ctx.files.additional_compiler_inputs, transitive = [transitive_mojodeps]),
        outputs = compile_outputs,
        arguments = [shim_args(ctx, mojo_toolchain.mojo, mojo_toolchain.preprocessed_build_env), args],
        mnemonic = "MojoCompile",
        progress_message = "%{label} compiling mojo object",
        env = {
            "MODULAR_CRASH_REPORTING_ENABLED": "false",
            "MODULAR_MOJO_MAX_COMPILERRT_PATH": "/dev/null",  # Make sure this fails if accessed
            "MODULAR_MOJO_MAX_LINKER_DRIVER": "/dev/null",  # Make sure this fails if accessed
            "MODULAR_MOJO_MAX_LLD_PATH": "/dev/null",  # Make sure this fails if accessed
            "PATH": "/dev/null",  # Avoid using the host's PATH
            "TEST_TMPDIR": ".",
        },
        use_default_shell_env = True,
        exec_group = "mojo_compile",
        toolchain = "//:toolchain_type",
        execution_requirements = {
            "supports-path-mapping": "1",
        },
    )

    feature_configuration = cc_common.configure_features(
        ctx = ctx,
        cc_toolchain = cc_toolchain,
        requested_features = ctx.features,
        unsupported_features = ctx.disabled_features,
    )
    object_linking_context = cc_common.create_linking_context(
        linker_inputs = depset([cc_common.create_linker_input(
            owner = ctx.label,
            libraries = depset([
                cc_common.create_library_to_link(
                    actions = ctx.actions,
                    pic_static_library = object_file,
                    alwayslink = True,
                ),
            ]),
        )]),
    )

    link_kwargs = {}
    if shared_library:
        link_kwargs["output_type"] = "dynamic_library"
        if ctx.attr.shared_lib_name:
            link_kwargs["main_output"] = ctx.actions.declare_file(ctx.attr.shared_lib_name)  # Only set if name is not using the default logic

    linking_outputs = link_hack(
        actions = ctx.actions,
        feature_configuration = feature_configuration,
        cc_toolchain = cc_toolchain,
        linking_contexts = [object_linking_context, ccdeps.linking_context],
        name = ctx.label.name,
        user_link_flags = ctx.attr.linkopts,
        **link_kwargs,
    )

    data = ctx.attr.data
    runfiles = ctx.runfiles(ctx.files.data)
    transitive_runfiles = [
        ctx.runfiles(transitive_files = py_toolchain.py3_runtime.files),
    ]
    if mojo_toolchain.extra_runfiles:
        transitive_runfiles.append(ctx.runfiles(files = mojo_toolchain.extra_runfiles))
    for target in data:
        transitive_runfiles.append(target[DefaultInfo].default_runfiles)

    python_imports = []
    for target in all_deps:
        transitive_runfiles.append(target[DefaultInfo].default_runfiles)

        if PyInfo in target:
            python_imports.append(target[PyInfo].imports)
            transitive_runfiles.append(
                ctx.runfiles(transitive_files = target[PyInfo].transitive_sources),
            )

    libpython = _find_libpython(ctx)

    # Collect transitive shared libraries that must exist at runtime, including
    # those propagated through mojo_library deps
    transitive_libraries = []
    for linker_input in ccdeps.linking_context.linker_inputs.to_list():
        for library in linker_input.libraries:
            if library.dynamic_library and not library.pic_static_library and not library.static_library:
                transitive_libraries.append(depset([library]))
                transitive_runfiles.append(ctx.runfiles(transitive_files = depset([library.dynamic_library, libpython])))

    python_path = ""
    for path in depset(transitive = python_imports).to_list():
        python_path += "../" + path + ":"

    default_path = ctx.attr.env.get("PATH") or ctx.configuration.default_shell_env.get("PATH") or "/usr/bin:/bin:/usr/sbin"
    runtime_env = resolve_env(mojo_toolchain.preprocessed_runtime_env, is_runtime = True) | dict(ctx.attr.env) | {
        "MODULAR_PYTHON_EXECUTABLE": py_toolchain.py3_runtime.interpreter.short_path,
        "MOJO_PYTHON": py_toolchain.py3_runtime.interpreter.short_path,
        "MOJO_PYTHON_LIBRARY": libpython.short_path,
        "PATH": paths.dirname(py_toolchain.py3_runtime.interpreter.short_path) + ":" + default_path,  # python < 3.11 doesn't set sys.executable correctly when Py_Initialize is called unless it's in the $PATH
        "PYTHONEXECUTABLE": py_toolchain.py3_runtime.interpreter.short_path,
        "PYTHONNOUSERSITE": "affirmative",
        "PYTHONPATH": python_path,
        "PYTHONSAFEPATH": "affirmative",
    }
    for key, value in runtime_env.items():
        runtime_env[key] = ctx.expand_make_variables(
            "env",
            ctx.expand_location(value, targets = data),
            {},
        )

    if shared_library:
        linker_input = cc_common.create_linker_input(
            owner = ctx.label,
            libraries = depset(
                [linking_outputs.library_to_link],
                transitive = transitive_libraries,
            ),
        )
        return [
            DefaultInfo(
                executable = linking_outputs.library_to_link.resolved_symlink_dynamic_library,
                runfiles = runfiles.merge_all(transitive_runfiles),
            ),
            PyInfo(
                imports = depset(["_main/" + paths.dirname(linking_outputs.library_to_link.dynamic_library.short_path)]),
                transitive_sources = depset([linking_outputs.library_to_link.dynamic_library]),
            ),
            CcInfo(
                linking_context = cc_common.create_linking_context(
                    linker_inputs = depset([linker_input]),
                ),
            ),
            # For the dynamic_deps of cc_binary and cc_shared_library. Owns no
            # cc_library targets another link could share, so nothing is
            # exported or reported as linked statically.
            CcSharedLibraryInfo(
                dynamic_deps = depset(),
                exports = [],
                link_once_static_libs = [],
                linker_input = linker_input,
            ),
            OutputGroupInfo(**output_group_kwargs),
        ]
    else:
        return [
            DefaultInfo(
                executable = linking_outputs.executable,
                runfiles = runfiles.merge_all(transitive_runfiles),
            ),
            RunEnvironmentInfo(
                environment = runtime_env,
            ),
            OutputGroupInfo(**output_group_kwargs),
        ]

mojo_binary = rule(
    implementation = lambda ctx: _mojo_binary_test_implementation(ctx),
    attrs = _ATTRS,
    exec_groups = _EXEC_GROUPS,
    toolchains = _TOOLCHAINS,
    fragments = ["cpp"],
    executable = True,
)

mojo_test = rule(
    implementation = lambda ctx: _mojo_binary_test_implementation(ctx),
    attrs = _ATTRS,
    exec_groups = _EXEC_GROUPS,
    toolchains = _TOOLCHAINS,
    fragments = ["cpp"],
    test = True,
    cfg = python_version_transition,
)

mojo_shared_library = rule(
    implementation = lambda ctx: _mojo_binary_test_implementation(ctx, shared_library = True),
    attrs = _ATTRS | {
        "shared_lib_name": attr.string(
            doc = "The name of the shared library to be created.",
        ),
    },
    exec_groups = _EXEC_GROUPS,
    toolchains = _TOOLCHAINS,
    fragments = ["cpp"],
)
