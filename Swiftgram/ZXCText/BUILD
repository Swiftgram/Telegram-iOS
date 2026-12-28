load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "ZXCText",
    module_name = "ZXCText",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Swiftgram/SGSimpleSettings:SGSimpleSettings",
        "//submodules/TelegramCore:TelegramCore",
    ],
    visibility = [
        "//visibility:public",
    ],
)

# The license must ship with the font.
filegroup(
    name = "Fonts",
    srcs = [
        "Fonts/CorrectionTape.ttf",
        "Fonts/CorrectionTape-License.txt",
    ],
    visibility = [
        "//visibility:public",
    ],
)
