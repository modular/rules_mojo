load("@rules_mojo//mojo:toolchain.bzl", "mojo_toolchain")

[
    config_setting(
        name = "{}_{}".format(os, cpu),
        constraint_values = [
            "@platforms//os:" + os,
            "@platforms//cpu:" + cpu,
        ],
    )
    for os, cpu in [
        ("linux", "aarch64"),
        ("linux", "x86_64"),
        ("macos", "aarch64"),
    ]
]

[
    alias(
        name = name,
        actual = select({
            ":linux_aarch64": "@mojo_compiler_linux_aarch64//" + path,
            ":linux_x86_64": "@mojo_compiler_linux_x86_64//" + path,
            ":macos_aarch64": "@mojo_compiler_macos_arm64//" + path,
        }),
    )
    for name, path in (
        # Resolves in the target configuration
        ("compiler_libraries", ":compiler_libraries"),
        ("runtime_libraries", ":runtime_libraries"),
        # Resolves in the exec configuration
        ("mojo", ":bin/mojo"),
        ("lld", ":bin/lld"),
    )
]

mojo_toolchain(
    name = "mojo_toolchain",
    implicit_deps = [":runtime_libraries"] + ([":std"] if "{INCLUDE_MOJOPKGS}" else []),
    lld = ":lld",
    mojo = ":mojo",
    precompile_tools = [":compiler_libraries"],
    visibility = ["//visibility:public"],
)

# Exec and target platforms are both handled inside :mojo_toolchain, so no
# constraints are needed. Unsupported platforms fail in its select()s.
toolchain(
    name = "toolchain",
    toolchain = ":mojo_toolchain",
    toolchain_type = "@rules_mojo//:toolchain_type",
)

alias(
    name = "std",
    actual = "@mojo_compiler_mojo_libs//:std",
)
