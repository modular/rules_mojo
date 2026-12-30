"""NVIDIA GPU detection for mojo_host_platform."""

load(":common.bzl", "gpu_constraints", "is_linux", "log_result", "lookup_gpu_constraint", "verbose_log")

def detect_nvidia(rctx, gpu_mapping):
    """Detects NVIDIA GPUs using nvidia-smi.

    Args:
        rctx: The repository context.
        gpu_mapping: Dict of nvidia-smi name substring -> constraint name.

    Returns:
        A list of constraint labels, empty if no supported GPU was found.
    """
    if not is_linux(rctx):
        return []

    nvidia_smi = rctx.which("nvidia-smi")
    verbose_log(rctx, "nvidia-smi path: {}".format(nvidia_smi))
    if not nvidia_smi:
        return []

    result = rctx.execute([nvidia_smi, "--query-gpu=gpu_name", "--format=csv,noheader"])
    log_result(rctx, nvidia_smi, result)
    if result.return_code != 0:
        return []

    lines = result.stdout.splitlines()
    if len(lines) == 0:
        fail("nvidia-smi succeeded but had no GPUs, please report this issue")

    constraint = lookup_gpu_constraint(
        rctx,
        lines[0],
        gpu_mapping,
        "Unrecognized nvidia-smi output, please add it to your gpu_mapping in the MODULE.bazel file: {}".format(lines),
    )
    if not constraint:
        return []
    return gpu_constraints("nvidia", constraint, len(lines))
