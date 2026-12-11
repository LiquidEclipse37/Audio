// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "RouteProbe",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "RouteProbeCore", targets: ["RouteProbeCore"]),
    ],
    targets: [
        .target(name: "RouteProbeCore"),
        .testTarget(name: "RouteProbeCoreTests", dependencies: ["RouteProbeCore"]),
    ]
)
