// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "RevFox",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(
            name: "RevFox",
            targets: ["RevFox"]
        ),
    ],
    targets: [
        .target(
            name: "RevFox",
            resources: [.copy("PrivacyInfo.xcprivacy")]
        ),
        .testTarget(
            name: "RevFoxTests",
            dependencies: ["RevFox"],
            resources: [.copy("Resources/Products.storekit")]
        ),
    ]
)
