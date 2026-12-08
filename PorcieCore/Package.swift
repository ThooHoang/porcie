// swift-tools-version: 5.9
import PackageDescription

// UI-free logic for Porcie: portion math, freshness, Slovak plurals/texts,
// the dish state machine (eat / undo / recalc / edit / archive) and small helpers.
// Only depends on Foundation so it can be tested with `swift test` on macOS
// and with `xcodebuild test` on an iOS simulator.
let package = Package(
    name: "PorcieCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "PorcieCore", targets: ["PorcieCore"])
    ],
    targets: [
        .target(name: "PorcieCore"),
        .testTarget(name: "PorcieCoreTests", dependencies: ["PorcieCore"])
    ]
)
