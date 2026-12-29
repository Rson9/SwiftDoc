// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftDoc",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "SwiftDocCore", targets: ["SwiftDocCore"]),
        .executable(name: "SwiftDoc", targets: ["SwiftDoc"]),
        .executable(name: "swiftdoc-cli", targets: ["SwiftDocCLI"])
    ],
    targets: [
        .target(
            name: "SwiftDocCore",
            path: "Sources/SwiftDocCore"
        ),
        .executableTarget(
            name: "SwiftDoc",
            dependencies: ["SwiftDocCore"],
            path: "Sources/SwiftDoc",
            resources: [
                .process("Resources")
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "Info.plist"
                ])
            ]
        ),
        .executableTarget(
            name: "SwiftDocCLI",
            dependencies: ["SwiftDocCore"],
            path: "Sources/SwiftDocCLI"
        )
    ]
)
