// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "swift-atomic-file-write-crash-consistency",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .watchOS(.v9),
        .tvOS(.v16)
    ],
    products: [
        .library(
            name: "AtomicFilePersistence",
            targets: ["AtomicFilePersistence"]
        ),
        .executable(
            name: "AtomicFileDemo",
            targets: ["AtomicFileDemo"]
        ),
        .executable(
            name: "AtomicFileBench",
            targets: ["AtomicFileBench"]
        )
    ],
    targets: [
        .target(
            name: "AtomicFilePersistence",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "AtomicFileDemo",
            dependencies: ["AtomicFilePersistence"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "AtomicFileBench",
            dependencies: ["AtomicFilePersistence"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "AtomicFilePersistenceTests",
            dependencies: ["AtomicFilePersistence"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
