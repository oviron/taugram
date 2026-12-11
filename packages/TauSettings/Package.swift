// swift-tools-version:5.9

import PackageDescription

let package = Package(
    name: "TauSettings",
    platforms: [.macOS(.v10_13)],
    products: [
        .library(name: "TauSettings", targets: ["TauSettings"]),
    ],
    dependencies: [
        .package(name: "SharedCore", path: "../SharedCore"),
        .package(name: "ApiCredentials", path: "../ApiCredentials"),
    ],
    targets: [
        .target(
            name: "TauSettings",
            dependencies: [
                .product(name: "SharedCore", package: "SharedCore", condition: nil),
                .product(name: "ApiCredentials", package: "ApiCredentials", condition: nil),
            ],
            path: "Sources/TauSettings"),
    ]
)
