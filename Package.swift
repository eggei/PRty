// swift-tools-version: 6.0
import PackageDescription

// The rules (PRtyCore) use nothing but Foundation, so CI tests them on Linux. The app needs macOS.
let package = Package(
    name: "prty",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PRtyCore"),
        .testTarget(name: "PRtyCoreTests", dependencies: ["PRtyCore"]),
    ]
)

#if os(macOS)
    package.targets += [
        .executableTarget(
            name: "prty",
            dependencies: ["PRtyCore"],
            path: "Sources/PRty",
            // In the program itself, so there is no folder of files to ship with it.
            resources: [
                .embedInCode("Raccoons/raccoons-light.png"), .embedInCode("Raccoons/raccoons-dark.png"),
            ],
            linkerSettings: [.linkedFramework("Carbon")]
        ),
        .testTarget(name: "PRtyTests", dependencies: ["prty", "PRtyCore"]),
    ]
#endif
