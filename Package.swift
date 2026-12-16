// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "Eclat",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(
            name: "Eclat",
            path: "Sources/Eclat",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "EclatTests",
            dependencies: ["Eclat"],
            path: "Tests/EclatTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
