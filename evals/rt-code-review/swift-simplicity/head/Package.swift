// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TrailLog",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TrailLog", targets: ["TrailLog"]),
    ],
    targets: [
        .target(name: "TrailLog"),
        .testTarget(name: "TrailLogTests", dependencies: ["TrailLog"]),
    ],
    swiftLanguageModes: [.v6]
)
