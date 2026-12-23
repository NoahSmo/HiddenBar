// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "HiddenBar",
    platforms: [.macOS(.v13)],
    targets: [
        // Logique pure, sans interface : testable avec `swift test`.
        .target(name: "HiddenBarCore", path: "Sources/HiddenBarCore"),
        .executableTarget(name: "HiddenBar", dependencies: ["HiddenBarCore"], path: "Sources/HiddenBar"),
        .testTarget(name: "HiddenBarCoreTests", dependencies: ["HiddenBarCore"], path: "Tests/HiddenBarCoreTests"),
    ]
)
