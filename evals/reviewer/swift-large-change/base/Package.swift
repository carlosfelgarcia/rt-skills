// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Earshot",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "EarshotKit", targets: ["EarshotKit"]),
    ],
    targets: [
        .target(
            name: "EarshotKit",
            swiftSettings: [
                .defaultIsolation(nil),
            ]
        ),
        .testTarget(
            name: "EarshotKitTests",
            dependencies: ["EarshotKit"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
