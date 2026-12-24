// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VzmahCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "VzmahCore", targets: ["VzmahCore"])],
    targets: [
        .target(name: "VzmahCore"),
        .testTarget(name: "VzmahCoreTests", dependencies: ["VzmahCore"]),
    ]
)
