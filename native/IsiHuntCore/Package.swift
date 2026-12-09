// swift-tools-version: 6.0

// Reine Spielregeln ohne SpriteKit/UIKit (ADR-0043, Phase 1). Das Paket muss
// mit `swift test` auf dem Mac laufen - Darstellung gehoert in die App.
import PackageDescription

let package = Package(
    name: "IsiHuntCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "IsiHuntCore", targets: ["IsiHuntCore"]),
    ],
    targets: [
        .target(
            name: "IsiHuntCore",
            resources: [.copy("Resources/balance-data.json")]
        ),
        .testTarget(
            name: "IsiHuntCoreTests",
            dependencies: ["IsiHuntCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
