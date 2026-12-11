// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Jotter",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "JotterSync", targets: ["JotterSync"]),
    ],
    targets: [
        .target(
            name: "JotterSync",
            swiftSettings: [
                .defaultIsolation(nil),
            ]
        ),
        .testTarget(
            name: "JotterSyncTests",
            dependencies: ["JotterSync"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
