// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ContextKitCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ContextKitCore", targets: ["ContextKitCore"]),
    ],
    targets: [
        .target(name: "ContextKitCore"),
        .testTarget(
            name: "ContextKitCoreTests",
            dependencies: ["ContextKitCore"]
        ),
    ]
)
