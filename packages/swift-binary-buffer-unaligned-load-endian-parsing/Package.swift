// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "swift-binary-buffer-unaligned-load-endian-parsing",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .watchOS(.v9),
        .tvOS(.v16)
    ],
    products: [
        .library(
            name: "BinaryBufferParsing",
            targets: ["BinaryBufferParsing"]
        ),
        .executable(
            name: "BinaryAlignmentProbe",
            targets: ["BinaryAlignmentProbe"]
        ),
        .executable(
            name: "BinaryParsingDemo",
            targets: ["BinaryParsingDemo"]
        ),
        .executable(
            name: "BinaryParsingBench",
            targets: ["BinaryParsingBench"]
        )
    ],
    targets: [
        .target(
            name: "BinaryBufferParsing",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "BinaryAlignmentProbe",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "BinaryParsingDemo",
            dependencies: ["BinaryBufferParsing"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "BinaryParsingBench",
            dependencies: ["BinaryBufferParsing"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "BinaryBufferParsingTests",
            dependencies: [
                "BinaryBufferParsing",
                "BinaryAlignmentProbe"
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
