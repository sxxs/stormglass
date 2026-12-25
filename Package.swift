// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Stormglass",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "Stormglass", targets: ["Stormglass"]),
        .executable(name: "stormglass-cli", targets: ["StormglassCLI"]),
    ],
    targets: [
        .target(name: "StormglassModel"),
        .target(name: "CSampler"),
        .target(name: "SamplerCore", dependencies: ["StormglassModel", "CSampler"]),
        .target(name: "StormglassUI", dependencies: ["StormglassModel"]),
        .executableTarget(name: "Stormglass", dependencies: ["StormglassModel", "SamplerCore", "StormglassUI"]),
        .executableTarget(name: "StormglassCLI", dependencies: ["StormglassModel", "SamplerCore"]),
        .executableTarget(name: "StormglassPromo", dependencies: ["StormglassModel", "StormglassUI"]),
        .testTarget(name: "SamplerCoreTests", dependencies: ["StormglassModel", "SamplerCore", "CSampler"]),
        .testTarget(name: "StormglassTests", dependencies: ["Stormglass"]),
        .testTarget(name: "StormglassUITests", dependencies: ["StormglassModel", "StormglassUI"]),
    ]
)
