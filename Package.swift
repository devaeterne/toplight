// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Toplight",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "NotchCore"),
        .executableTarget(name: "Toplight", dependencies: ["NotchCore"]),
        .testTarget(name: "NotchCoreTests", dependencies: ["NotchCore"]),
    ],
    swiftLanguageModes: [.v5]
)
