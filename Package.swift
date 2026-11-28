// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OmenCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "OmenCore", targets: ["OmenCore"])],
    targets: [
        .target(name: "OmenCore", path: "Omen/Core"),
        .testTarget(name: "OmenCoreTests", dependencies: ["OmenCore"], path: "Tests/Core")
    ]
)
