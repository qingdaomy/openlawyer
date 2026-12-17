// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OpenLawyerCore",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(name: "OpenLawyerCore", targets: ["OpenLawyerCore"])
    ],
    targets: [
        .target(
            name: "OpenLawyerCore",
            path: "Sources/OpenLawyerCore",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "OpenLawyerCoreTests",
            dependencies: ["OpenLawyerCore"],
            path: "Tests/OpenLawyerCoreTests"
        )
    ]
)
