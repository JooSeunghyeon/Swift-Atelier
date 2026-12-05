// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "swift-task-group-fanout-concurrency-limit",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .watchOS(.v9),
        .tvOS(.v16)
    ],
    products: [
        .library(
            name: "TaskGroupLimit",
            targets: ["TaskGroupLimit"]
        ),
        .executable(
            name: "TaskGroupLimitDemo",
            targets: ["TaskGroupLimitDemo"]
        )
    ],
    targets: [
        .target(
            name: "TaskGroupLimit",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "TaskGroupLimitTests",
            dependencies: ["TaskGroupLimit"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "TaskGroupLimitDemo",
            dependencies: ["TaskGroupLimit"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
