// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeadlineSector09",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(name: "DeadlineCore", targets: ["DeadlineCore"]),
        .executable(name: "DeadlineSector09", targets: ["DeadlineSector09"]),
        .executable(name: "DeadlineVerifier", targets: ["DeadlineVerifier"]),
    ],
    targets: [
        .target(
            name: "DeadlineCore",
            resources: [
                .copy("Resources/Art"),
            ],
            linkerSettings: [
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("GameController"),
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ImageIO"),
                .linkedFramework("QuartzCore"),
            ]
        ),
        .executableTarget(
            name: "DeadlineSector09",
            dependencies: ["DeadlineCore"],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("MetalKit"),
            ]
        ),
        .executableTarget(
            name: "DeadlineVerifier",
            dependencies: ["DeadlineCore"],
            linkerSettings: [
                .linkedFramework("Metal"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ImageIO"),
            ]
        ),
    ]
)
