"""Mojo related providers."""

MojoInfo = provider(
    doc = "Information about how to build a Mojo target.",
    fields = {
        "import_paths": "Depset of struct(package = File, import_path = str). Each element is a mojoc file paired with its relative import path.",
        "mojodeps": "The precompiled mojo files required by the target",
        "ccdeps": "A merged CcInfo of the cc dependencies of the target and its transitive Mojo dependencies.",
    },
)

MojoToolchainInfo = provider(
    doc = "Provider holding the tools for building Mojo targets.",
    fields = {
        "copts": "Additional compiler options to pass to the Mojo compiler.",
        "build_env": "Dict of environment variables to set during compilation. Additive on precompile_env.",
        "preprocessed_build_env": "Like build_env, but as a `dict[string, list[string | File]]` of pieces whose concatenation is the value. Useful for manual path mapping.",
        "build_tools": "Extra files to make available to the compiler during compilation. Additive on precompile_tools.",
        "precompile_copts": "Additional compiler options to pass to the Mojo compiler when running 'mojo precompile'.",
        "precompile_env": "Dict of environment variables to set during precompilation.",
        "preprocessed_precompile_env": "Like precompile_env, but as a `dict[string, list[string | File]]` of pieces whose concatenation is the value. Useful for manual path mapping.",
        "precompile_tools": "Extra files to make available to the compiler during precompilation.",
        "lld": "The lld compiler executable to link with",
        "mojo": "The mojo compiler executable to build with",
        "implicit_deps": "Implicit dependencies that every target should depend on, providing either CcInfo, or MojoInfo",
        "runtime_env": "Dict of environment variables to set during runtime.",
        "preprocessed_runtime_env": "Like runtime_env, but as a `dict[string, list[string | File]]` of pieces whose concatenation is the value. Useful for manual path mapping.",
        "extra_runfiles": "Extra files to make available during runtime.",
    },
)

MojoCoptsToolchainInfo = provider(
    doc = "Provider holding additional compiler options for the Mojo compiler.",
    fields = {
        "copts": "Additional compiler options to pass to the Mojo compiler.",
        "precompile_copts": "Additional compiler options to pass to the Mojo compiler when running 'mojo precompile'.",
    },
)

MojoGPUToolchainInfo = provider(
    doc = "Provider holding information about the GPU being targeted by Mojo.",
    fields = {
        "brand": "The brand of the GPU, e.g., 'amd', 'nvidia'",
        "has_4_gpus": "Whether the target supports at least 4 GPUs",
        "multi_gpu": "Whether the target supports multiple GPUs",
        "name": "The name of the GPU, e.g., 'a100', 'mi325'",
        "target_accelerator": "The target accelerator, e.g., 'nvidia:90a', 'amdgpu:gfx942', can be passed to the Mojo compiler",
    },
)
