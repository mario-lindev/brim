// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Brim",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Brim",
            path: "Sources/Brim",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("LocalAuthentication"),
                .linkedFramework("EventKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Vision"),
                .linkedFramework("OpenDirectory"),
            ]
        )
    ]
)
