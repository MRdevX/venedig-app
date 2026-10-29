// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "venedig",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "VenedigCore", targets: ["VenedigCore"]),
        .executable(name: "venedig", targets: ["venedig-cli"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0"),
    ],
    targets: [
        .target(
            name: "VenedigCore",
            path: "Sources/VenedigCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "venedig-cli",
            dependencies: [
                "VenedigCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            path: "Sources/venedig-cli",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "VenedigCoreTests",
            dependencies: ["VenedigCore"],
            path: "Tests/VenedigCoreTests",
            resources: [.copy("Fixtures")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
