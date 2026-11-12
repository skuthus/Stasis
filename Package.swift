// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Stasis",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "StasisKit", targets: ["StasisKit"]),
        .executable(name: "stasis", targets: ["stasis"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        .target(name: "StasisKit", resources: [.copy("Resources/Bundles")]),
        .executableTarget(
            name: "stasis",
            dependencies: [
                "StasisKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(name: "StasisKitTests", dependencies: ["StasisKit"]),
    ]
)
