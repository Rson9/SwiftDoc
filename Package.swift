// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftDoc",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SwiftDoc", targets: ["SwiftDoc"])
    ],
    targets: [
        .executableTarget(
            name: "SwiftDoc",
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
        )
    ]
)
