// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ScriptCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [.library(name: "ScriptCore", targets: ["ScriptCore"])],
    targets: [
        .target(name: "ScriptCore"),
        .testTarget(name: "ScriptCoreTests", dependencies: ["ScriptCore"]),
    ]
)
