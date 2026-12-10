// swift-tools-version:5.5
import PackageDescription

let package = Package(
    name: "JHChart",
    platforms: [.iOS(.v12), .macCatalyst(.v14)],
    products: [
        .library(name: "JHChart", targets: ["JHChart"])
    ],
    targets: [
        .target(
            name: "JHChart",
            path: "JHChartDemo/JHChart",
            publicHeadersPath: ".",
            linkerSettings: [
                .linkedFramework("UIKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("Accessibility")
            ]
        )
    ]
)
