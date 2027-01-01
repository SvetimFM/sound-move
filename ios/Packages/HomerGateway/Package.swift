// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HomerGateway",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "HomerGateway", targets: ["HomerGateway"])
    ],
    dependencies: [
        .package(path: "../HomerContracts"),
        // Fix round 1 item A3: `RedactedDocumentText` (the type-safe wrapper `ClassERedaction`
        // produces) lives in HomerDomain next to the redaction logic itself.
        .package(path: "../HomerDomain"),
        // Fix round 1 item 5: `PreparedInventoryInput` (the type-safe wrapper `InventoryImagePrep`
        // produces) lives in HomerData next to the image-prep logic itself, mirroring
        // HomerDomain's own `RedactedDocumentText` above - `GatewayClientProtocol.
        // inventoryFromCapture` takes it so preparation can't be skipped.
        .package(path: "../HomerData"),
    ],
    targets: [
        .target(name: "HomerGateway", dependencies: ["HomerContracts", "HomerDomain", "HomerData"]),
        .testTarget(name: "HomerGatewayTests", dependencies: ["HomerGateway", "HomerDomain", "HomerData"]),
    ]
)
