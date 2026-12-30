"""Helpers shared by mojo_host_platform GPU detectors.

A detector is a function `detect(rctx, gpu_mapping) -> list[str]` that returns
the constraint_value labels to add to the host platform. It must return an empty
list when it does not apply to the current host (wrong OS, tool not installed,
no GPUs found, ...).
"""

GPU_TOOLCHAINS = "@mojo_gpu_toolchains//:"

def verbose_log(rctx, msg):
    if rctx.getenv("MOJO_VERBOSE_GPU_DETECT"):
        # buildifier: disable=print
        print(msg)

def log_result(rctx, binary, result):
    verbose_log(
        rctx,
        "\n------ {binary}:\nexit status: {exit_status}\nstdout: {stdout}\nstderr: {stderr}\n------ end {binary} info"
            .format(
            binary = binary,
            exit_status = result.return_code,
            stdout = result.stdout,
            stderr = result.stderr,
        ),
    )

def fail_unknown_gpu(rctx, msg):
    """Fails, unless the user opted into ignoring unknown GPUs."""
    if rctx.getenv("MOJO_IGNORE_UNKNOWN_GPUS") == "1":
        # buildifier: disable=print
        print("WARNING: ignoring unknown GPU, to support it, add it to the gpu_mapping in the MODULE.bazel: {}".format(msg))
    else:
        fail(msg)

def lookup_gpu_constraint(rctx, text, gpu_mapping, error):
    """Finds the toolchain constraint label for the GPU described by `text`.

    Args:
        rctx: The repository context.
        text: Tool output to search for a gpu_mapping key.
        gpu_mapping: Dict of substring -> constraint name (or empty string to ignore).
        error: Message used if no mapping matches.

    Returns:
        The constraint label, or None if the GPU is ignored or unrecognized.
    """
    for gpu_name, constraint in gpu_mapping.items():
        if gpu_name in text:
            if constraint:
                return GPU_TOOLCHAINS + "{}_gpu".format(constraint)
            return None

    fail_unknown_gpu(rctx, error)
    return None

def gpu_constraints(vendor, model_constraint, count = 1):
    """Builds the full constraint list for a detected set of GPUs.

    Args:
        vendor: Vendor constraint name, e.g. "nvidia" for `:nvidia_gpu`.
        model_constraint: Label of the specific GPU model constraint.
        count: Number of GPUs detected.

    Returns:
        A list of constraint labels.
    """
    constraints = [
        model_constraint,
        GPU_TOOLCHAINS + "{}_gpu".format(vendor),
        GPU_TOOLCHAINS + "has_gpu",
    ]
    if count > 1:
        constraints.append(GPU_TOOLCHAINS + "has_multi_gpu")
    if count >= 4:
        constraints.append(GPU_TOOLCHAINS + "has_4_gpus")
    return constraints

def is_linux(rctx):
    return rctx.os.name == "linux" and rctx.os.arch in ("amd64", "aarch64")

def is_apple_silicon_mac(rctx):
    return rctx.os.name == "mac os x" and rctx.os.arch == "aarch64"
