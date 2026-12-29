load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "ZXCGhost",
    module_name = "ZXCGhost",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
    ],
    visibility = [
        "//visibility:public",
    ],
)

# Compiled into TelegramCore: it needs Postbox transactions and the API.
filegroup(
    name = "ZXCGhostTelegramCore",
    srcs = glob([
        "TelegramCore/**/*.swift",
    ]),
    visibility = [
        "//submodules/TelegramCore:__pkg__",
    ],
)
