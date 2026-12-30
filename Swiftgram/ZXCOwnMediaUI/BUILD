load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "ZXCOwnMediaUI",
    module_name = "ZXCOwnMediaUI",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Swiftgram/SGStrings:SGStrings",
        "//Swiftgram/ZXCOwnMedia:ZXCOwnMedia",
        "//submodules/AccountContext:AccountContext",
        "//submodules/Display:Display",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/TelegramPresentationData:TelegramPresentationData",
        "//submodules/UndoUI:UndoUI",
    ],
    visibility = [
        "//visibility:public",
    ],
)
