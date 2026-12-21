// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Kalam",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Kalam",
            path: "Sources/Kalam",
            resources: [.copy("Resources/AppIcon.png")]
        ),
        .executableTarget(
            name: "KalamLauncher",
            path: "Sources/KalamLauncher"
        ),
    ]
)
