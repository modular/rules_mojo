"""Helpers internal to rules_mojo."""

load("@bazel_features//:features.bzl", "bazel_features")
load("@bazel_skylib//lib:paths.bzl", "paths")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load("//mojo:providers.bzl", "MojoInfo")

MOJO_EXTENSIONS = ("mojo",)

def collect_mojoinfo(deps):
    """Get a combined MojoInfo from all the passed dependencies.

    Args:
        deps: A list of dependencies to collect MojoInfo and CcInfo from.

    Returns:
        A tuple (imports, mojodeps, ccdeps): `imports` is a depset of
        struct(package, import_path) entries for building -I flags, `mojodeps`
        is a depset of the precompiled mojo Files for action inputs, and
        `ccdeps` is a single merged CcInfo of every cc dependency, both those
        depended on directly and those propagated through MojoInfo, for use in
        final compile and link actions.
    """
    import_paths = []
    mojodeps = []
    cc_infos = []
    for dep in deps:
        if MojoInfo in dep:
            info = dep[MojoInfo]
            mojodeps.append(info.mojodeps)
            import_paths.append(info.import_paths)
            cc_infos.append(info.ccdeps)
        if CcInfo in dep:
            cc_infos.append(dep[CcInfo])

    return (
        depset(transitive = import_paths),
        depset(transitive = mojodeps),
        cc_common.merge_cc_infos(cc_infos = cc_infos),
    )

def format_import(dep):
    return ["-I", paths.normalize(paths.join(dep.package.dirname, dep.import_path))]

def is_exec_config(ctx):
    """Determines whether the current configuration is an exec configuration.

    Args:
        ctx: The rule context.

    Returns:
        Whether the current configuration is an exec configuration.
    """

    # TODO: Remove once we drop 9.x
    if bazel_features.rules.is_tool_configuration_public and ctx.configuration.is_tool_configuration():
        return True
    elif ctx.bin_dir.path.endswith("-exec/bin"):  # NOTE: 9.0.0 or <8.7.0 with --experimental_platform_in_output_dir
        return True
    elif "-exec-" in ctx.bin_dir.path:
        return True

    return False

def _package_relative_label(ctx, label):
    # type: (ctx, string) -> Label
    """Emulate ctx.package_relative_label in Bazel 8

    Can drop this and replace with ctx.package_relative_label once we drop 8.x support.
    """

    if label.startswith(":"):
        # Relative path
        label = "@@" + ctx.label.repo_name + "//" + ctx.label.package + label
    elif label.startswith("//"):
        label = "@@" + ctx.label.repo_name + label
    elif label.startswith("@") and not label.startswith("@@"):
        label = "@" + label
    return Label(label)

def _extract_label(ctx, copt):
    # type: (ctx, string) -> tuple[string, Label]
    """Split a copt into a format string and a label.

    Take something like `--foo=$(location :bar)` and get `:bar` as a label
    This is a minimum working version, there are likely cases that don't work,
    but there are currently no uses for those extra cases.
    """

    start = -1
    labelstart = -1
    labelend = -1
    end = -1

    # Not sure if we should even support all of these.
    for var in ["execpath", "rootpath", "rlocationpath", "location"]:
        start = copt.find("$(" + var)
        if start != -1:
            # Add the "$(" and a space at the end
            labelstart = start + 2 + len(var) + 1
            break
    if start == -1:
        fail("expected one of $(execpath), $(rootpath), $(rlocationpath), or $(location)")
    end = start + copt[start:].find(")")
    if end == -1:
        fail("expected closing )")
    labelend = end
    label_string = copt[labelstart:labelend]
    format_string = copt[:start] + "%s" + copt[end + 1:]

    label = _package_relative_label(ctx, label_string)

    return format_string, label

def _labels_similar(label1, label2):
    """Without the full repo mapping, determine if two labels are close enough to count them as equal.

    Also replacable when `ctx.package_relative_label` is available."""

    if label1.name != label2.name:
        return False
    if label1.package != label2.package:
        return False
    if label1.repo_name not in label2.repo_name and label2.repo_name not in label1.repo_name:
        return False
    return True

def _find_file(label, targets):
    # type: (Label, list[Target]) -> File
    """Finds a label in a list of targets. Asserts that it exists and maps to exactly one file."""
    for target in targets:
        if label != target.label and not _labels_similar(label, target.label):
            continue
        files = target.files.to_list()
        if len(files) != 1:
            fail("expected {} to expand to exactly one file, got {}".format(label, len(files)))
        return files[0]
    fail("unable to map {} to an input".format(label))

def handle_copt(ctx, copt, args):
    # type: (ctx, string, Args) -> None
    """Handles make variable expansion in copts

    This is primarily necessary to support path mapping
    when labels are passed via a copt.

    Args:
        ctx: the context
        copt: the copt
        args: Args object to add to
    """
    if "$(" in copt:
        format_string, label = _extract_label(ctx, copt)
        input_file = _find_file(label, ctx.attr.additional_compiler_inputs)
        args.add(input_file, format = format_string)
    else:
        args.add(copt)

def parse_env(ctx, env, targets):
    # type: (ctx, dict[string, string], list[Target]) -> dict[string, tuple[string, File | None]]
    """Parses the values of an env dict without expanding paths.

    ctx.expand_location can't be used for this since it doesn't support path
    mapping, so $(location), $(execpath) and $(rootpath) are instead turned into
    File references that get expanded by resolve_env, or by an Args object, once
    the action is being constructed.

    Args:
        ctx: The rule context, used to resolve labels.
        env: Dict of str -> str, where values may contain $(location <label>),
            $(execpath <label>) or $(rootpath <label>).
        targets: Targets that labels in env may refer to.

    Returns:
        Mapping from each env var key to either a plain string or a format string and a file.
    """
    result = {}
    for key, value in env.items():
        if "$(" in value:
            format_string, label = _extract_label(ctx, value)
            input_file = _find_file(label, targets)
            result[key] = (format_string, input_file)
        else:
            result[key] = (value, None)
    return result

def _format_value(value, is_runtime):
    # type: (tuple[string, File | None], bool) -> string
    fmt, file = value
    if file != None:
        return fmt % (file.short_path if is_runtime else file.path)
    else:
        return fmt

def resolve_env(env, is_runtime = False):
    # type: (dict[string, tuple[string, File | None]], bool) -> dict[string, string]
    """Turns the output of parse_env into plain strings.

    NOTE: This does not support path mapping, the paths are always the unmapped
    ones. Only use for envs that can't be path mapped.

    Args:
        env: Output of parse_env.
        is_runtime: Whether the paths are for runtime, in which case all
            file references are runfiles-relative.

    Returns:
        Dict of str -> str.
    """
    return {
        key: _format_value(value, is_runtime)
        for key, value in env.items()
    }

def shim_args(ctx, mojo, env):
    # type: (ctx, Label, dict[string, tuple[string, File | None]]) -> Args
    """Creates the args that make env_shim.sh run mojo with the given env.

    The result should be passed first in `arguments`, with env_shim.sh as the
    action's executable.

    Args:
        ctx: The rule context.
        mojo: The real mojo executable.
        env: Output of parse_env, to set when running mojo.

    Returns:
        An Args object.
    """
    args = ctx.actions.args()
    for key, (fmt, file) in sorted(env.items()):
        if file != None:
            # fmt is already a format string with a single %s for the file.
            args.add(file, format = "--env=" + key.replace("%", "%%") + "=" + fmt)
        else:
            args.add("--env=" + key + "=" + fmt)
    args.add("--")
    args.add(mojo)
    return args

def env_shim_attrs(exec_group = None):
    """Private attributes a rule needs to run mojo through the env shim.

    Args:
        exec_group: The exec group the shim runs in, or None for the default one.

    Returns:
        Dict of attributes to merge into the rule's attrs.
    """
    return {
        "_env_shim": attr.label(
            default = Label("//mojo/private:env_shim.sh"),
            allow_single_file = True,
            executable = True,
            cfg = config.exec(exec_group) if exec_group else "exec",
        ),
    }
