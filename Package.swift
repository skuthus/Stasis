// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Stasis",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "StasisKit", targets: ["StasisKit"]),
        .executable(name: "stasis", targets: ["stasis"]),
        .executable(name: "StasisMac", targets: ["StasisMac"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
        .package(url: "https://github.com/apple/swift-certificates", from: "1.6.0"),
        .package(url: "https://github.com/apple/swift-crypto", from: "3.10.0"),
    ],
    targets: [
        .target(
            name: "StasisKit",
            dependencies: [
                .product(name: "X509", package: "swift-certificates"),
                .product(name: "_CryptoExtras", package: "swift-crypto"),
            ],
            resources: [.copy("Resources/Bundles"), .copy("Resources/Companions")]
        ),
        .executableTarget(
            name: "stasis",
            dependencies: [
                "StasisKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .executableTarget(name: "StasisMac", dependencies: ["StasisKit"]),
        .testTarget(name: "StasisKitTests", dependencies: ["StasisKit"]),
    ]
)
