// swift-tools-version:5.9

import PackageDescription

let package = Package(
    name: "TauSpeech",
    platforms: [.macOS(.v10_13)],
    products: [
        .library(name: "TauSpeechProtocol", targets: ["TauSpeechProtocol"]),
        .library(name: "TauSpeech", targets: ["TauSpeech"]),
    ],
    dependencies: [
        .package(name: "SharedCore", path: "../SharedCore"),
    ],
    targets: [
        .target(
            name: "TauSpeechProtocol",
            dependencies: [],
            path: "Sources/TauSpeechProtocol"),
        .target(
            name: "TauSpeech",
            dependencies: [
                "TauSpeechProtocol",
                .product(name: "SharedCore", package: "SharedCore", condition: nil),
            ],
            path: "Sources/TauSpeech"),
    ]
)
