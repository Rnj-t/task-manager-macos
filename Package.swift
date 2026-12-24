// swift-tools-version: 6.2
import PackageDescription

// Le noyau ne dépend pas de macOS : ses tests tournent partout.
var cibles: [Target] = [
    .target(name: "Noyau"),
    .testTarget(name: "NoyauTests", dependencies: ["Noyau"]),
]

#if os(macOS)
cibles.append(.executableTarget(name: "TaskManager", dependencies: ["Noyau"]))
#endif

let package = Package(
    name: "TaskManager",
    platforms: [.macOS("27.0")],
    targets: cibles,
    swiftLanguageModes: [.v5]
)
