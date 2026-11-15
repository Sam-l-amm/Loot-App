// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ShelfCheckKit",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "ShelfCheckKit", targets: ["ShelfCheckKit"]),
    ],
    targets: [
        .target(name: "ShelfCheckKit"),
        .testTarget(name: "ShelfCheckKitTests", dependencies: ["ShelfCheckKit"]),
    ]
)
