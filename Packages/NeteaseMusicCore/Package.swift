// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NeteaseMusicCore",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(name: "NeteaseMusicCore", targets: ["NeteaseMusicCore"]),
        .executable(name: "NeteaseMusicCoreChecks", targets: ["NeteaseMusicCoreChecks"])
    ],
    targets: [
        .target(
            name: "NeteaseMusicCore",
            path: "Sources/NeteaseMusicCore"
        ),
        .executableTarget(
            name: "NeteaseMusicCoreChecks",
            dependencies: ["NeteaseMusicCore"],
            path: "Checks"
        )
    ]
)
