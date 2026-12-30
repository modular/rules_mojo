"""Apple Metal GPU detection for mojo_host_platform."""

load(":common.bzl", "gpu_constraints", "is_apple_silicon_mac", "log_result", "lookup_gpu_constraint")

def detect_metal(rctx, gpu_mapping):
    """Detects Apple GPUs using system_profiler.

    Args:
        rctx: The repository context.
        gpu_mapping: Dict of "Metal Support" line substring -> constraint name.

    Returns:
        A list of constraint labels, empty if no supported GPU was found.
    """
    if not is_apple_silicon_mac(rctx):
        return []

    result = rctx.execute(["/usr/bin/sw_vers", "--productVersion"])
    log_result(rctx, "/usr/sbin/sw_vers --productVersion", result)
    if result.return_code != 0:
        fail("sw_vers failed, please report this issue: {}".format(result.stderr))
    major_version = int(result.stdout.split(".")[0])
    if major_version < 15:
        return []  # Metal < 3.2 is not supported

    result = rctx.execute(["/usr/sbin/system_profiler", "SPDisplaysDataType"])
    if result.return_code != 0:
        return []  # TODO: Should we fail instead?

    log_result(rctx, "/usr/sbin/system_profiler SPDisplaysDataType", result)

    metal_version = None
    for line in result.stdout.splitlines():
        if "Metal Support:" in line:
            metal_version = line
            break

    if not metal_version:  # macOS VMs may not have GPUs attached
        return []

    constraint = lookup_gpu_constraint(
        rctx,
        metal_version,
        gpu_mapping,
        "Unrecognized system_profiler output, please add it to your gpu_mapping in the MODULE.bazel file: {}".format(result.stdout),
    )
    if not constraint:
        return []
    return gpu_constraints("apple", constraint)
