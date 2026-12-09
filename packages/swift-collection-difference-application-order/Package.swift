// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "swift-collection-difference-application-order",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .watchOS(.v9),
        .tvOS(.v16)
    ],
    products: [
        .library(
            name: "DifferenceOrder",
            targets: ["DifferenceOrder"]
        ),
        .executable(
            name: "DifferenceOrderDemo",
            targets: ["DifferenceOrderDemo"]
        )
    ],
    targets: [
        .target(
            name: "DifferenceOrder",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "DifferenceOrderTests",
            dependencies: ["DifferenceOrder"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "DifferenceOrderDemo",
            dependencies: ["DifferenceOrder"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
