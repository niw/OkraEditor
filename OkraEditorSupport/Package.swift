// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "OkraEditorSupport",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v27)
    ],
    products: [
        .library(
            name: "OkraEditorSupport",
            targets: [
                "OkraEditorSupport"
            ]
        ),
    ],
    targets: [
        .target(
            name: "OkraEditorSupport"
        ),
        .testTarget(
            name: "OkraEditorSupportTests",
            dependencies: [
                "OkraEditorSupport"
            ]
        ),
    ],
    swiftLanguageModes: [
        .v6
    ]
)
