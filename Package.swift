// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ButtonDown",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
            name: "ButtonDown",
            path: "Sources/ButtonDown"
        )
    ]
)
