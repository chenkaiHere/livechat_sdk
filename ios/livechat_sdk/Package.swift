// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "livechat_sdk",
    platforms: [
        .iOS("15.6")
    ],
    products: [
        .library(name: "livechat-sdk", targets: ["livechat_sdk"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        .package(url: "https://github.com/livechat/chat-window-ios.git", from: "2.0.26"),
    ],
    targets: [
        .target(
            name: "livechat_sdk",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "LiveChat", package: "chat-window-ios"),
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
