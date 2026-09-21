// swift-tools-version: 6.1
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "LoupeFeature",
    platforms: [.macOS(.v14)],
    products: [
        .library(
            name: "LoupeFeature",
            targets: ["LoupeFeature"]
        ),
        .executable(
            name: "loupe",
            targets: ["LoupeCLI"]
        ),
    ],
    targets: [
        .target(
            name: "LoupeFeature"
        ),
        .executableTarget(
            name: "LoupeCLI",
            dependencies: ["LoupeFeature"]
        ),
        .testTarget(
            name: "LoupeFeatureTests",
            dependencies: [
                "LoupeFeature"
            ]
        ),
    ]
)
