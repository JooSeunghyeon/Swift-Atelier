// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "swift-mutex-compound-operation-atomicity",
    platforms: [
        .macOS(.v15),
        .iOS(.v18),
        .watchOS(.v11),
        .tvOS(.v18),
        .visionOS(.v2)
    ],
    products: [
        .library(
            name: "MutexAtomicity",
            targets: ["MutexAtomicity"]
        ),
        .executable(
            name: "MutexAtomicityDemo",
            targets: ["MutexAtomicityDemo"]
        )
    ],
    targets: [
        .target(
            name: "MutexAtomicity",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "MutexAtomicityTests",
            dependencies: ["MutexAtomicity"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "MutexAtomicityDemo",
            dependencies: ["MutexAtomicity"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
