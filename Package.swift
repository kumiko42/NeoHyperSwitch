// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HyperSwitch",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "HyperSwitch", targets: ["HyperSwitch"])
    ],
    targets: [
        .executableTarget(
            name: "HyperSwitch",
            path: "Sources/HyperSwitch",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
