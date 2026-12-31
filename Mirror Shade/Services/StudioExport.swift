import ModelIO
import RealityKit
import SceneKit
import UIKit

@available(iOS 18.0, *)
nonisolated enum StudioExport: String, CaseIterable {
    case usdz, usda, usdc, reality, scn, obj, stl, ply, abc

    var supported: Bool {
        switch self {
        case .usdz, .usda, .reality, .scn: true
        default:
            MDLAsset.canImportFileExtension("usda")
                && MDLAsset.canExportFileExtension(rawValue)
        }
    }

    var usesSourceFiles: Bool {
        switch self {
        case .usdz, .reality: false
        default: true
        }
    }

    var bundled: Bool { self == .usda || self == .usdc || self == .obj }

    func convert(_ source: URL, name: String) async throws -> URL {
        let folder = source.deletingLastPathComponent()
        let url = folder.appending(path: name).appendingPathExtension(rawValue)
        switch self {
        case .usdz:
            return source
        case .reality:
            let model = try await Entity(contentsOf: source)
            try await model.write(to: url)
        case .scn:
            let scene = try SCNScene(url: source)
            // Embed the image so the scene survives being moved off the device.
            let data = try Data(contentsOf: folder.appending(path: "ink.png"))
            guard let texture = UIImage(data: data) else {
                throw DrawingUSDZ.Failure.rendering
            }
            scene.rootNode.enumerateChildNodes { node, _ in
                for material in node.geometry?.materials ?? [] {
                    material.diffuse.contents = texture
                }
            }
            guard
                scene.write(
                    to: url,
                    options: nil,
                    delegate: nil,
                    progressHandler: nil
                )
            else {
                throw DrawingUSDZ.Failure.rendering
            }
        case .usda:
            break
        default:
            guard supported else { throw DrawingUSDZ.Failure.rendering }
            let asset = MDLAsset(url: source)
            guard asset.count > 0 else { throw DrawingUSDZ.Failure.rendering }
            try asset.export(to: url)
        }
        guard bundled else { return url }

        // Keep relative material and texture references valid after sharing.
        let scene = self == .usda ? source : url
        var files = [
            (scene.lastPathComponent, try Data(contentsOf: scene)),
            (
                "ink.png",
                try Data(contentsOf: folder.appending(path: "ink.png"))
            ),
        ]
        if self == .obj {
            let mtl = scene.deletingPathExtension().appendingPathExtension(
                "mtl"
            )
            files.append((mtl.lastPathComponent, try Data(contentsOf: mtl)))
        }
        let archive = url.appendingPathExtension("zip")
        try DrawingUSDZ.package(files).write(to: archive, options: .atomic)
        return archive
    }
}
