import RealityKit
import UIKit

@available(iOS 18.0, *)
@MainActor
final class StudioBoneOverlay {
    let root = Entity()
    private let rest: [SIMD3<Float>]
    private var markers: [ModelEntity] = []
    private var links: [ModelEntity] = []
    private var selected = -1

    init(clip: StudioRig, bounds: BoundingBox, image: CGImage) {
        var size = bounds.extents
        if clip.skeleton == .drawing {
            let unit = Float(0.2) / Float(max(image.width, image.height))
            size = [
                Float(image.width) * unit, Float(image.height) * unit, size.z,
            ]
        }
        rest = clip.points(
            center: clip.skeleton == .drawing ? .zero : bounds.center,
            size: size
        )
        let radius = max(0.001, max(size.x, size.y) * 0.016)
        let sphere = MeshResource.generateSphere(radius: radius)
        let bar = MeshResource.generateBox(size: 1)
        for _ in rest {
            let marker = ModelEntity(mesh: sphere)
            let link = ModelEntity(mesh: bar)
            root.addChild(link)
            root.addChild(marker)
            markers.append(marker)
            links.append(link)
        }
    }

    func update(
        mesh: ModelEntity,
        clip: StudioRig,
        selection: Int,
        visible: Bool
    ) {
        let transforms = mesh.jointTransforms
        let rig = clip.rig
        root.isEnabled =
            visible && transforms.count == rest.count
            && rig.joints.count == rest.count
        guard root.isEnabled else { return }
        var world = [simd_float4x4]()
        for i in rest.indices {
            let parent = rig.parent(i)
            let local = transforms[i].matrix
            let matrix = i == 0 ? local : world[parent] * local
            world.append(matrix)
            let tip = matrix * SIMD4(rest[i] - rest[parent], 1)
            let end = SIMD3(tip.x, tip.y, tip.z)
            let start = SIMD3(
                matrix.columns.3.x,
                matrix.columns.3.y,
                matrix.columns.3.z
            )
            markers[i].position = end
            let length = simd_distance(start, end)
            links[i].isEnabled = length > 0.00001
            if length > 0.00001 {
                links[i].position = (start + end) / 2
                links[i].scale = [0.0015, length, 0.0015]
                links[i].orientation = simd_quatf(
                    from: [0, 1, 0],
                    to: (end - start) / length
                )
            }
            if selection != selected {
                var material = UnlitMaterial(
                    color: i == selection ? .yellow : .cyan
                )
                material.readsDepth = false
                material.writesDepth = false
                markers[i].model?.materials = [material]
                links[i].model?.materials = [material]
            }
        }
        selected = selection
    }
}
