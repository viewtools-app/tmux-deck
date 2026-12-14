// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TmuxDeck",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "DeckCore"),
        .executableTarget(name: "TmuxDeck", dependencies: ["DeckCore"]),
        .testTarget(name: "DeckCoreTests", dependencies: ["DeckCore"], resources: [.copy("Fixtures")]),
    ]
)
