// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HomerContracts",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "HomerContracts", targets: ["HomerContracts"])
    ],
    targets: [
        .target(name: "HomerContracts"),
        .testTarget(
            name: "HomerContractsTests",
            dependencies: ["HomerContracts"],
            resources: [.copy("Fixtures")]
        ),
        // Not a product: generated from the codegen's own test-only schema set
        // (tools/codegen/test/fixtures/) by `runCodegenCoverage` (tools/codegen/src/cli.ts), so
        // every emitter feature - maps, nested nullable refs, unions, enums - compiles and runs
        // under `swift test`, not just Vitest snapshots.
        .target(name: "CodegenCoverage", dependencies: ["HomerContracts"]),
        .testTarget(
            name: "CodegenCoverageTests",
            dependencies: ["CodegenCoverage", "HomerContracts"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
