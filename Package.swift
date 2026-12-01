// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "e9ctl",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "e9ctl", targets: ["e9ctl"]),
        .library(name: "E9Kit", targets: ["E9Kit"]),
        .library(name: "TerminalKit", targets: ["TerminalKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        .target(name: "E9Kit"),
        .target(name: "TerminalKit"),
        .executableTarget(
            name: "e9ctl",
            dependencies: [
                "E9Kit",
                "TerminalKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(name: "E9KitTests", dependencies: ["E9Kit"]),
        .testTarget(name: "TerminalKitTests", dependencies: ["TerminalKit"]),
    ]
)
