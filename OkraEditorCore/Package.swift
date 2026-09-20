// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "OkraEditorCore",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v27)
    ],
    products: [
        .library(
            name: "OkraEditorCore",
            targets: [
                "OkraEditorCore"
            ]
        ),
    ],
    targets: [
        .target(
            name: "OkraEditorCore"
        ),
        .testTarget(
            name: "OkraEditorCoreTests",
            dependencies: [
                "OkraEditorCore"
            ]
        ),
    ],
    swiftLanguageModes: [
        .v6
    ]
)
