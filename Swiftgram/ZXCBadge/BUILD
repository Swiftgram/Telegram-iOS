load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "ZXCBadge",
    module_name = "ZXCBadge",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/TelegramUI/Components/EmojiStatusComponent:EmojiStatusComponent",
    ],
    visibility = [
        "//visibility:public",
    ],
)
