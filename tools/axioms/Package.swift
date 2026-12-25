// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "axioms",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "axioms", targets: ["axioms"])],
    targets: [
        .target(name: "AxiomsCore"),
        .executableTarget(name: "axioms", dependencies: ["AxiomsCore"]),
        .testTarget(name: "AxiomsCoreTests", dependencies: ["AxiomsCore"]),
    ]
)
