// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "OkraEditorKit",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v27)
    ],
    products: [
        .library(
            name: "OkraEditorKit",
            targets: [
                "OkraEditorKit"
            ]
        ),
    ],
    dependencies: [
        .package(name: "OkraEditorCore", path: "../OkraEditorCore")
    ],
    targets: [
        .target(
            name: "OkraEditorKit",
            dependencies: [
                .product(name: "OkraEditorCore", package: "OkraEditorCore")
            ]
        ),
        .testTarget(
            name: "OkraEditorKitTests",
            dependencies: [
                "OkraEditorKit"
            ]
        ),
    ],
    swiftLanguageModes: [
        .v6
    ]
)
