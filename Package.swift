// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "venedig",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "VenedigModel", targets: ["VenedigModel"]),
        .library(name: "VenedigCore", targets: ["VenedigCore"]),
        .library(name: "VenedigRemote", targets: ["VenedigRemote"]),
        .executable(name: "venedig", targets: ["venedig-cli"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0"),
    ],
    targets: [
        .target(
            name: "VenedigModel",
            path: "Sources/VenedigModel",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "VenedigCore",
            dependencies: ["VenedigModel"],
            path: "Sources/VenedigCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "VenedigRemote",
            dependencies: ["VenedigModel"],
            path: "Sources/VenedigRemote",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "venedig-cli",
            dependencies: [
                "VenedigCore",
                "VenedigModel",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            path: "Sources/venedig-cli",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "VenedigCoreTests",
            dependencies: ["VenedigCore", "VenedigModel"],
            path: "Tests/VenedigCoreTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "VenedigRemoteTests",
            dependencies: ["VenedigRemote", "VenedigModel"],
            path: "Tests/VenedigRemoteTests",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
