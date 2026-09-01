// swift-tools-version: 6.3
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "OkraEditorSupport",
    platforms: [
        .macOS(.v26)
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
