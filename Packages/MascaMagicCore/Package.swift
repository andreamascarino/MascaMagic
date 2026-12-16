// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "MascaMagicCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MascaMagicCore", targets: ["MascaMagicCore"]),
        // Strumento diagnostico da riga di comando per le prove sul Mac di Andrea.
        .executable(name: "mascamagic-diag", targets: ["mascamagic-diag"]),
    ],
    targets: [
        .target(
            name: "MascaMagicCore",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .executableTarget(
            name: "mascamagic-diag",
            dependencies: ["MascaMagicCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "MascaMagicDiagTests",
            dependencies: ["mascamagic-diag", "MascaMagicCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "MascaMagicCoreTests",
            dependencies: ["MascaMagicCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
