// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DelayLogic",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [.library(name: "DelayLogic", targets: ["DelayLogic"])],
    targets: [
        .target(name: "DelayLogic"),
        .testTarget(name: "DelayLogicTests", dependencies: ["DelayLogic"]),
    ]
)
