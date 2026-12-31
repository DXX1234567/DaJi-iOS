// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DaJi",
    platforms: [.iOS(.v16)],
    products: [
        .library(name: "DaJi", targets: ["DaJi"])
    ],
    targets: [
        .target(
            name: "DaJi",
            path: "DaJi",
            exclude: ["App/DaJiApp.swift", "UI/SettingsView.swift"]
        )
    ]
)
