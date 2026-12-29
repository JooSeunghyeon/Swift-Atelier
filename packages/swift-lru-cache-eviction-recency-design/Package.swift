// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "swift-lru-cache-eviction-recency-design",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .watchOS(.v9),
        .tvOS(.v16)
    ],
    products: [
        .library(
            name: "LRUCacheDesign",
            targets: ["LRUCacheDesign"]
        ),
        .executable(
            name: "LRUCacheDemo",
            targets: ["LRUCacheDemo"]
        ),
        .executable(
            name: "LRUCacheBench",
            targets: ["LRUCacheBench"]
        )
    ],
    targets: [
        .target(
            name: "LRUCacheDesign",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "LRUCacheDemo",
            dependencies: ["LRUCacheDesign"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "LRUCacheBench",
            dependencies: ["LRUCacheDesign"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "LRUCacheDesignTests",
            dependencies: ["LRUCacheDesign"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
