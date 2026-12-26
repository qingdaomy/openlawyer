// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OpenLawyerCore",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(name: "OpenLawyerCore", targets: ["OpenLawyerCore"]),
        .executable(name: "OpenLawyerSelfTest", targets: ["OpenLawyerSelfTest"])
    ],
    targets: [
        .target(
            name: "OpenLawyerCore",
            path: "Sources/OpenLawyerCore",
            resources: [
                .process("Resources")
            ]
        ),
        .executableTarget(
            name: "OpenLawyerSelfTest",
            dependencies: ["OpenLawyerCore"],
            path: "Sources/OpenLawyerSelfTest"
        ),
        .testTarget(
            name: "OpenLawyerCoreTests",
            dependencies: ["OpenLawyerCore"],
            path: "Tests/OpenLawyerCoreTests"
        )
    ]
)
