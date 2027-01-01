// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HomerData",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "HomerData", targets: ["HomerData"])
    ],
    dependencies: [
        .package(path: "../HomerContracts"),
        .package(path: "../HomerDomain"),
        // Pinned to an exact version, not a range: schemas/README.md and CLAUDE.md call for
        // reproducible builds, and GRDB is the one third-party package this project allows
        // (CLAUDE.md "Swift" conventions).
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.11.1"),
    ],
    targets: [
        .target(
            name: "HomerData",
            dependencies: [
                "HomerContracts",
                "HomerDomain",
                .product(name: "GRDB", package: "GRDB.swift"),
            ],
        ),
        .testTarget(name: "HomerDataTests", dependencies: ["HomerData", .product(name: "GRDB", package: "GRDB.swift")]),
    ]
)
