// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacLook",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "MacLook", targets: ["MacLook"])
    ],
    targets: [
        .executableTarget(
            name: "MacLook",
            path: "Sources/MacLook"
        )
    ]
)
