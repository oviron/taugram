// swift-tools-version:5.5
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "ApiCredentials",
    platforms: [.macOS(.v10_13)],
    products: [
        .library(
            name: "ApiCredentials",
            targets: ["ApiCredentials"]),
    ],
    dependencies: [],
    targets: [
        .target(
            name: "ApiCredentials",
            dependencies: []),
        .testTarget(
            name: "ApiCredentialsTests",
            dependencies: ["ApiCredentials"]),
    ]
)
