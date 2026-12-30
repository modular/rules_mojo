"""AMD GPU detection for mojo_host_platform."""

load(":common.bzl", "gpu_constraints", "is_linux", "log_result", "lookup_gpu_constraint", "verbose_log")

def _rocm_tool(rctx, name):
    # ROCm installs its tools under /opt/rocm/bin, which a repository rule's
    # PATH may not include.
    path = rctx.path("/opt/rocm/bin/" + name)
    return path if path.exists else None

def _constraint_for_series(rctx, series, gpu_mapping):
    return lookup_gpu_constraint(
        rctx,
        series,
        gpu_mapping,
        "Unrecognized amd-smi/rocm-smi output, please add it to your gpu_mapping in the MODULE.bazel file: {}".format(series),
    )

def _constraint_from_amd_smi(rctx, blob, gpu_mapping):
    for value in blob:
        # Some boards, such as the Framework Desktop's Strix Halo, report "N/A"
        # for every board field, so fall back to the ASIC's marketing name and
        # its gfx target.
        board = value.get("board", {})
        asic = value.get("asic", {})
        candidates = [
            board.get("product_name", ""),
            asic.get("market_name", ""),
            asic.get("target_graphics_version", ""),
        ]
        for series in candidates:
            if series and series != "N/A" and [name for name in gpu_mapping if name in series]:
                return _constraint_for_series(rctx, series, gpu_mapping)
        return _constraint_for_series(rctx, " / ".join(candidates), gpu_mapping)
    fail("Unrecognized amd-smi output, please report: {}".format(blob))

def _constraint_from_rocm_smi(rctx, blob, gpu_mapping):
    for value in blob.values():
        return _constraint_for_series(rctx, value["Card Series"], gpu_mapping)
    fail("Unrecognized rocm-smi output, please report: {}".format(blob))

def _detect_with_rocm_smi(rctx, rocm_smi, gpu_mapping):
    if not rocm_smi:
        return []

    result = rctx.execute([rocm_smi, "--json", "--showproductname"])
    log_result(rctx, rocm_smi, result)

    # stdout is empty when the driver is not initialized
    if result.return_code != 0 or len(result.stdout) == 0:
        return []

    blob = json.decode(result.stdout)
    if len(blob.keys()) == 0:
        fail("rocm-smi succeeded but didn't actually have any GPUs, please report this issue")

    constraint = _constraint_from_rocm_smi(rctx, blob, gpu_mapping)
    if not constraint:
        return []
    return gpu_constraints("amd", constraint, len(blob.keys()))

def _detect_with_amd_smi(rctx, amd_smi, gpu_mapping):
    """Returns constraints, or None if amd-smi failed and the caller should fall back."""
    result = rctx.execute([amd_smi, "static", "--json"])
    log_result(rctx, amd_smi, result)
    if result.return_code != 0:
        return None

    # amd-smi outputs warnings to stdout, filter them out
    json_lines = [line for line in result.stdout.splitlines() if not line.startswith("WARNING:")]
    failure_sentinel = {"DECODE": "FAILED"}
    blob = json.decode("\n".join(json_lines), default = failure_sentinel)
    if blob == failure_sentinel:
        fail("amd-smi output was not valid json, please report this issue: {}".format(result.stdout))

    if "gpu_data" in blob:
        blob = blob["gpu_data"]
    if len(blob) == 0:
        fail("amd-smi succeeded but didn't actually have any GPUs, please report this issue")

    constraint = _constraint_from_amd_smi(rctx, blob, gpu_mapping)
    if not constraint:
        return []
    return gpu_constraints("amd", constraint, len(blob))

def detect_amd(rctx, gpu_mapping):
    """Detects AMD GPUs using amd-smi, falling back to rocm-smi.

    Args:
        rctx: The repository context.
        gpu_mapping: Dict of amd-smi/rocm-smi name substring -> constraint name.

    Returns:
        A list of constraint labels, empty if no supported GPU was found.
    """
    if not is_linux(rctx):
        return []

    # amd-smi supersedes rocm-smi
    amd_smi = rctx.which("amd-smi") or _rocm_tool(rctx, "amd-smi")
    rocm_smi = rctx.which("rocm-smi") or _rocm_tool(rctx, "rocm-smi")
    verbose_log(rctx, "rocm-smi path: {}, amd-smi path: {}".format(rocm_smi, amd_smi))

    if amd_smi:
        constraints = _detect_with_amd_smi(rctx, amd_smi, gpu_mapping)
        if constraints != None:
            return constraints

        # amd-smi can fail when rocm-smi succeeds, fallback accordingly
    return _detect_with_rocm_smi(rctx, rocm_smi, gpu_mapping)
