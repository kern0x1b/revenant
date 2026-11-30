// swift-tools-version: 6.0
import PackageDescription

let package = Package(name: "fixture", platforms: [.iOS(.v18)], targets: [
    .target(name: "cadd"),
    .executableTarget(name: "app", dependencies: ["cadd"]),
])
