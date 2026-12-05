// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Wiimote2Mac",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "WiimoteCore"),
        .target(name: "WiimoteSystem", dependencies: ["WiimoteCore"]),
        .executableTarget(name: "Wiimote2Mac", dependencies: ["WiimoteCore", "WiimoteSystem"]),
        .executableTarget(name: "Recorder", dependencies: ["WiimoteCore", "WiimoteSystem"]),
        .executableTarget(name: "EventEcho"),
        .executableTarget(name: "StallProbe"),
        .testTarget(name: "WiimoteCoreTests", dependencies: ["WiimoteCore"], resources: [.copy("Fixtures")]),
        .testTarget(name: "WiimoteSystemTests", dependencies: ["WiimoteSystem"]),
    ],
    swiftLanguageModes: [.v5]
)
