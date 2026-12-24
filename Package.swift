// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MirrorShadeMaskTests",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "Masks", path: "Mirror Shade/Rendering",
                exclude: ["CanvasScene.swift", "CanvasRenderer.swift", "ColorConversion.swift", "LayerBlending.swift",
                          "DrawingRenderer.swift", "FillEngine.swift", "FillEngine+Painting.swift"],
                sources: ["FillMask.swift"]),
        .testTarget(name: "MaskTests", dependencies: ["Masks"], path: "Tests")
    ]
)
