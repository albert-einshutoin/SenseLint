// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SenseLint", platforms: [.macOS(.v14)],
    products: [
        .library(name: "SenseLint", targets: ["SenseLint"]),
        .executable(name: "senselint", targets: ["SenseLintCLI"])
    ],
    targets: [
        .target(name: "SenseLint"),
        .executableTarget(name: "SenseLintCLI", dependencies: ["SenseLint"]),
        .testTarget(name: "SenseLintTests", dependencies: ["SenseLint"])
    ]
)
