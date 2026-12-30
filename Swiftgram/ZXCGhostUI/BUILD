load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "ZXCGhostUI",
    module_name = "ZXCGhostUI",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Swiftgram/SGStrings:SGStrings",
        "//Swiftgram/ZXCGhost:ZXCGhost",
        "//Swiftgram/ZXCHiddenChatsUI:ZXCHiddenChatsUI",
        "//submodules/AccountContext:AccountContext",
        "//submodules/AppBundle:AppBundle",
        "//submodules/ContextUI:ContextUI",
        "//submodules/Display:Display",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/TelegramPresentationData:TelegramPresentationData",
        "//submodules/TelegramUI/Components/NavigationBarComponent:NavigationBarComponent",
        "//submodules/UndoUI:UndoUI",
    ],
    visibility = [
        "//visibility:public",
    ],
)
