// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Oqryn",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Oqryn", targets: ["AURA"]),
        .executable(name: "OqrynEngine", targets: ["AURAEngine"])
    ],
    targets: [
        .systemLibrary(name: "CSQLite"),
        .executableTarget(name: "AURA", dependencies: ["CSQLite"]),
        .executableTarget(name: "AURAEngine")
    ]
)
