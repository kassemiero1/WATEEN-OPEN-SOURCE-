// swift-tools-version:5.9
import PackageDescription

// A pretend Whoop band for the Mac, to test pairing and live heart rate in
// Wateen before the real band arrives. macOS only (CoreBluetooth peripheral).
let package = Package(
    name: "FakeBand",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../Packages/WateenCore")],
    targets: [
        .executableTarget(name: "fakeband", dependencies: [.product(name: "WateenCore", package: "WateenCore")],
                          path: "Sources/FakeBand",
                          // Embeds Info.plist (Bluetooth usage text) so macOS lets it use Bluetooth.
                          linkerSettings: [.unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT",
                                                         "-Xlinker", "__info_plist", "-Xlinker", "Tools/FakeBand/Info.plist"])]),
    ]
)
