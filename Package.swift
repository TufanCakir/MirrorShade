// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MirrorShadeMaskTests",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "Masks", path: "Mirror Shade/Editor",
                exclude: ["ContentView.swift", "Exporter.swift", "Models.swift", "PencilInput.swift",
                          "FillSettings.swift", "FillEngine.swift", "FillPanel.swift"],
                sources: ["FillMask.swift"]),
        .testTarget(name: "MaskTests", dependencies: ["Masks"], path: "Tests")
    ]
)
