// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BowieBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "BowieBar", targets: ["BowieBar"])
    ],
    targets: [
        .executableTarget(
            name: "BowieBar",
            path: "Sources/BowieBar",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("CoreBluetooth"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("IOKit"),
                .linkedFramework("Carbon")
            ]
        )
    ]
)
