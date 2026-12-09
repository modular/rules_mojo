load("@bazel_skylib//lib:paths.bzl", "paths")
load("@rules_cc//cc:defs.bzl", "cc_import", "cc_library")

package(default_visibility = ["//visibility:public"])

exports_files(glob(["bin/*"]))

_COMPILER_LIBRARIES = [
    (
        paths.split_extension(library)[0],
        library,
    )
    for library in glob(
        [
            # Globbed to allow .so or .dylib
            "lib/libAsyncRTRuntimeGlobals.*",
            "lib/libMSupportGlobals.*",
        ],
        allow_empty = False,
    ) + glob(
        # Only used in Mojo 1.3+
        [
            "lib/libLLVMSupport.*",
            "lib/libLLVM.*",
            "lib/libMLIR.*",
            "lib/libMDriverCompilation.*",
            "lib/libclangBasic.*",
        ],
        allow_empty = True,
    )
]

_RUNTIME_LIBRARIES = [
    (
        paths.split_extension(library)[0],
        library,
    )
    for library in glob(
        [
            # Globbed to allow .so or .dylib
            "lib/libAsyncRTRuntimeGlobals.*",
            "lib/libKGENCompilerRTShared.*",
            "lib/libMSupportGlobals.*",
        ],
        allow_empty = False,
    ) + glob(
        # Only used in Mojo 1.3+
        [
            "lib/libLLVMSupport.*",
        ],
        allow_empty = True,
    )
]

[
    cc_import(
        name = name,
        shared_library = library,
    )
    for name, library in set(_RUNTIME_LIBRARIES + _COMPILER_LIBRARIES)
]

# Libraries the compiler itself needs to run.
filegroup(
    name = "compiler_libraries",
    srcs = [lib for _, lib in _COMPILER_LIBRARIES],
)

# Libraries that compiled programs for this platform link against.
cc_library(
    name = "runtime_libraries",
    deps = [name for name, _ in _RUNTIME_LIBRARIES],
)
