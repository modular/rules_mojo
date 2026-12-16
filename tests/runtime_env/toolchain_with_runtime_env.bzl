"""A Mojo toolchain that adds runtime environment variables to another one."""

load("//mojo:providers.bzl", "MojoToolchainInfo")

def _toolchain_with_runtime_env_impl(ctx):
    base = ctx.attr.toolchain[platform_common.ToolchainInfo].mojo_toolchain_info
    fields = {
        field: getattr(base, field)
        for field in dir(base)
        if field not in ("to_json", "to_proto")
    }
    fields["runtime_env"] = base.runtime_env | ctx.attr.runtime_env
    fields["preprocessed_runtime_env"] = base.preprocessed_runtime_env | {
        key: [value]
        for key, value in ctx.attr.runtime_env.items()
    }
    return [
        platform_common.ToolchainInfo(
            mojo_toolchain_info = MojoToolchainInfo(**fields),
        ),
    ]

toolchain_with_runtime_env = rule(
    implementation = _toolchain_with_runtime_env_impl,
    attrs = {
        "runtime_env": attr.string_dict(),
        "toolchain": attr.label(mandatory = True),
    },
)
