// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HomerDomain",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "HomerDomain", targets: ["HomerDomain"])
    ],
    dependencies: [
        .package(path: "../HomerContracts")
    ],
    targets: [
        .target(name: "HomerDomain", dependencies: ["HomerContracts"]),
        .testTarget(name: "HomerDomainTests", dependencies: ["HomerDomain"], resources: [.copy("Fixtures")]),
    ]
)
