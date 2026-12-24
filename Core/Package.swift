// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RefleksyCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "RefleksyCore", targets: ["RefleksyCore"])],
    targets: [
        .target(name: "RefleksyCore"),
        .testTarget(name: "RefleksyCoreTests", dependencies: ["RefleksyCore"]),
    ]
)
