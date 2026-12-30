// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NeoHyperSwitch",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "NeoHyperSwitch", targets: ["NeoHyperSwitch"])
    ],
    targets: [
        .executableTarget(
            name: "NeoHyperSwitch",
            path: "Sources/NeoHyperSwitch",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "NeoHyperSwitchTests",
            dependencies: ["NeoHyperSwitch"],
            path: "Tests/NeoHyperSwitchTests",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
