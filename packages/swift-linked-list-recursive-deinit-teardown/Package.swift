// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "swift-linked-list-recursive-deinit-teardown",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .watchOS(.v9),
        .tvOS(.v16)
    ],
    products: [
        .library(
            name: "DeinitTeardown",
            targets: ["DeinitTeardown"]
        ),
        .executable(
            name: "DeinitTeardownDemo",
            targets: ["DeinitTeardownDemo"]
        ),
        .executable(
            name: "DeinitTeardownBench",
            targets: ["DeinitTeardownBench"]
        )
    ],
    targets: [
        .target(
            name: "DeinitTeardown",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "DeinitTeardownTests",
            dependencies: ["DeinitTeardown"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "DeinitTeardownDemo",
            dependencies: ["DeinitTeardown"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "DeinitTeardownBench",
            dependencies: ["DeinitTeardown"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
