// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "swift-substring-search-overlap-kmp-boundary",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .watchOS(.v9),
        .tvOS(.v16)
    ],
    products: [
        .library(
            name: "SubstringSearchDesign",
            targets: ["SubstringSearchDesign"]
        ),
        .executable(
            name: "SubstringSearchDemo",
            targets: ["SubstringSearchDemo"]
        ),
        .executable(
            name: "SubstringSearchBench",
            targets: ["SubstringSearchBench"]
        )
    ],
    targets: [
        .target(
            name: "SubstringSearchDesign",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "SubstringSearchDemo",
            dependencies: ["SubstringSearchDesign"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "SubstringSearchBench",
            dependencies: ["SubstringSearchDesign"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "SubstringSearchDesignTests",
            dependencies: ["SubstringSearchDesign"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
