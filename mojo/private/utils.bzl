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
    args.add_joined(
        parse_value(ctx, copt, ctx.attr.additional_compiler_inputs),
        join_with = "",
        map_each = _arg_piece_to_string,  # Formatting Files here is what lets Bazel path map them
        omit_if_empty = False,
    )

_LOCATION_VARS = ["execpath", "rootpath", "rlocationpath", "location"]

def parse_value(ctx, value, targets):
    # type: (ctx, string, list[Target]) -> list[string | File]
    """Parses a string without expanding paths.

    ctx.expand_location can't be used for this since it doesn't support path
    mapping, so $(location), $(execpath), $(rootpath) and $(rlocationpath) are
    instead turned into File references, which are expanded by Args once the
    action is being constructed.

    `a$(location :b)c$(location :d)` becomes `["a", <File b>, "c", <File d>]`.

    Args:
        ctx: The rule context, used to resolve labels.
        value: A string that may contain any number of $(location <label>) style
            references, each expanding to exactly one file.
        targets: Targets that labels in value may refer to.

    Returns:
        A list of pieces, each of which is either a literal string or a File.
        The value is the concatenation of all pieces.
    """
    pieces = []
    rest = value
    for _ in range(len(value) + 1):
        start = rest.find("$(")
        if start == -1:
            break
        end = rest.find(")", start)
        if end == -1:
            fail("expected closing ) in {}".format(value))
        variable, _, label = rest[start + 2:end].partition(" ")
        if variable not in _LOCATION_VARS:
            fail("unsupported variable $({}) in {}, expected one of {}".format(variable, value, _LOCATION_VARS))
        if rest[:start]:
            pieces.append(rest[:start])
        pieces.append(_find_file(_package_relative_label(ctx, label.strip()), targets))
        rest = rest[end + 1:]
    if rest:
        pieces.append(rest)
    return pieces

def parse_env(ctx, env, targets):
    # type: (ctx, dict[string, string], list[Target]) -> dict[string, list[string | File]]
    """Applies parse_value to each value of an env dict."""
    return {key: parse_value(ctx, value, targets) for key, value in env.items()}

def _piece_to_string(piece, is_runtime = False):
    # type: (string | File, bool) -> string
    if type(piece) == "string":
        return piece
    return piece.short_path if is_runtime else piece.path

def _arg_piece_to_string(piece):
    # NOTE: Not _piece_to_string directly, since Args passes extra arguments to map_each functions that accept them.
    return _piece_to_string(piece)

def resolve_env(env, is_runtime = False):
    # type: (dict[string, list[string | File]], bool) -> dict[string, string]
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
        key: "".join([_piece_to_string(piece, is_runtime) if type(piece) == "File" else piece for piece in pieces])
        for key, pieces in env.items()
    }

def shim_args(ctx, mojo, env):
    # type: (ctx, File, dict[string, list[string | File]]) -> Args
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
    for key, pieces in sorted(env.items()):
        # Only the (escaped) variable name goes in the format string.
        args.add_joined(
            pieces,
            join_with = "",
            map_each = _arg_piece_to_string,  # Formatting Files here is what lets Bazel path map them
            format_joined = "--env=" + key.replace("%", "%%") + "=%s",  # Only the (escaped) name goes in the format string
            omit_if_empty = False,
        )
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
