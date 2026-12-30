"""Setup a host platform that takes into account current GPU hardware.

Repository rule attributes cannot hold functions, so extensibility is provided
by `mojo_host_platform_rule`, a factory that binds a list of detector functions
into a new repository rule. A detector has the signature
`detect(rctx, gpu_mapping) -> list[str]`, returning the constraint_value labels
to add to the host platform (or an empty list if it doesn't apply). See
//mojo/host_platform:common.bzl for helpers.

To support extra hardware, define your own rule in a .bzl file:

    load("@rules_mojo//mojo:mojo_host_platform.bzl", "DEFAULT_DETECTORS", "mojo_host_platform_rule")

    my_host_platform = mojo_host_platform_rule(
        detectors = DEFAULT_DETECTORS + [my_detector],
    )
"""

load("//mojo/host_platform:amd.bzl", "detect_amd")
load("//mojo/host_platform:metal.bzl", "detect_metal")
load("//mojo/host_platform:nvidia.bzl", "detect_nvidia")

DEFAULT_DETECTORS = [
    detect_nvidia,
    detect_amd,
    detect_metal,
]

def mojo_host_platform_rule(detectors, extra_environ = []):
    """Creates a repository rule that generates a host platform using `detectors`.

    Args:
        detectors: List of functions `detect(rctx, gpu_mapping) -> list[str]`,
            each returning constraint_value labels for the GPUs it found.
        extra_environ: Additional environment variables the detectors read, so
            that changes to them invalidate the repository.

    Returns:
        A repository rule taking a `gpu_mapping` attribute.
    """

    def _impl(rctx):
        constraints = []
        for detect in detectors:
            for constraint in detect(rctx, rctx.attr.gpu_mapping):
                if constraint not in constraints:
                    constraints.append(constraint)

        rctx.file("WORKSPACE.bazel", "workspace(name = {})".format(rctx.attr.name))
        rctx.file("BUILD.bazel", """
platform(
    name = "mojo_host_platform",
    parents = ["@platforms//host"],
    visibility = ["//visibility:public"],
    constraint_values = [{constraints}],
    exec_properties = {{
        "no-remote-exec": "1",
    }},
)
""".format(constraints = ", ".join(['"{}"'.format(x) for x in constraints])))

    return repository_rule(
        implementation = _impl,
        configure = True,
        environ = [
            "MOJO_IGNORE_UNKNOWN_GPUS",
            "MOJO_VERBOSE_GPU_DETECT",
            # Ignored, can be set by wrappers to force redetection.
            "MOJO_HOST_FINGERPRINT",
        ] + extra_environ,
        attrs = {
            "gpu_mapping": attr.string_dict(
                doc = "A dictionary of GPU strings from nvidia-smi or amd-smi, mapped to supported GPUs defined by mojo.gpu_toolchains()",
            ),
        },
    )

mojo_host_platform = mojo_host_platform_rule(detectors = DEFAULT_DETECTORS)
