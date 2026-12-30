load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# Compiled into TelegramCore: it needs Postbox messages.
filegroup(
    name = "ZXCEditHistoryTelegramCore",
    srcs = glob([
        "TelegramCore/**/*.swift",
    ]),
    visibility = [
        "//submodules/TelegramCore:__pkg__",
    ],
)

swift_library(
    name = "ZXCEditHistory",
    module_name = "ZXCEditHistory",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Swiftgram/SGStrings:SGStrings",
        "//submodules/AccountContext:AccountContext",
        "//submodules/Display:Display",
        "//submodules/ItemListUI:ItemListUI",
        "//submodules/PresentationDataUtils:PresentationDataUtils",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/TelegramPresentationData:TelegramPresentationData",
        "//submodules/TelegramStringFormatting:TelegramStringFormatting",
        "//submodules/UndoUI:UndoUI",
    ],
    visibility = [
        "//visibility:public",
    ],
)
