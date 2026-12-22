// swift-tools-version:5.9
import PackageDescription

// WateenCore holds everything that is pure logic: sun math,
// the Hijri calendar, intake models (caffeine, water) and the band interface.
// It has no UI and no Apple-only frameworks beyond Foundation, so it can be
// tested quickly with `swift test` and reused by widgets or a watch app later.
let package = Package(
    name: "WateenCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "WateenCore", targets: ["WateenCore"]),
    ],
    targets: [
        .target(name: "WateenCore"),
        .testTarget(name: "WateenCoreTests", dependencies: ["WateenCore"]),
    ]
)
