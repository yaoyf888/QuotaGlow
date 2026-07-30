// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "QuotaGlow",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "QuotaGlow", targets: ["QuotaGlow"])
    ],
    targets: [
        .executableTarget(
            name: "QuotaGlow",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .testTarget(
            name: "QuotaGlowTests",
            dependencies: ["QuotaGlow"]
        )
    ],
    swiftLanguageModes: [.v5]
)
