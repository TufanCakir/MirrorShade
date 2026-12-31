import RealityKit
import SwiftUI
import UIKit

@available(iOS 18.0, *)
@MainActor
final class StudioBoneOverlay {
    let root = Entity()
    private let baseRoot: SIMD3<Float>
    private let size: SIMD3<Float>
    weak var projection: StudioProjection?
    private var matrices: [simd_float4x4] = []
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
        self.size = size
        baseRoot = clip.points(center: .zero, size: size)[0]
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
        projection: StudioProjection,
        mesh: ModelEntity,
        clip: StudioRig,
        selection: Int,
        visible: Bool,
        editing: Bool
    ) {
        self.projection = projection
        let transforms = mesh.jointTransforms
        let rig = clip.rig
        root.isEnabled =
            visible && transforms.count == rest.count
            && rig.joints.count == rest.count
        guard root.isEnabled else { return }
        var world = [simd_float4x4]()
        let points = editing ? clip.points(center: .zero, size: size) : []
        for i in rest.indices {
            let parent = rig.parent(i)
            let local = transforms[i].matrix
            let matrix = i == 0 ? local : world[parent] * local
            world.append(matrix)
            let tip = matrix * SIMD4(rest[i] - rest[parent], 1)
            var end = SIMD3(tip.x, tip.y, tip.z)
            var start = SIMD3(
                matrix.columns.3.x,
                matrix.columns.3.y,
                matrix.columns.3.z
            )
            if editing {
                let center = rest[0] - baseRoot
                end = points[i] + center
                start = points[parent] + center
            }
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
        matrices = world
        selected = selection
    }

    func nearest(_ point: CGPoint) -> Int? {
        guard root.isEnabled, let content = projection?.content else {
            return nil
        }
        var best: Int?
        var distance: CGFloat = 26
        for (i, marker) in markers.enumerated() {
            guard
                let p = content.project(
                    point: marker.position(relativeTo: nil),
                    to: .local
                )
            else { continue }
            let d = hypot(p.x - point.x, p.y - point.y)
            if d < distance {
                distance = d
                best = i
            }
        }
        return best
    }

    // Intersect both touches with the same local plane to preserve the grab offset.
    func moved(
        _ clip: StudioRig,
        index: Int,
        from: CGPoint,
        to: CGPoint,
        editing: Bool,
        snap: Bool
    ) -> StudioRig {
        guard let content = projection?.content,
            matrices.indices.contains(index)
        else { return clip }
        var result = clip
        var rig = clip.rig
        guard rig.joints.indices.contains(index) else { return clip }
        let parent = rig.parent(index)
        let transform =
            !editing && index != 0 ? matrices[parent] : matrix_identity_float4x4
        let inverse = simd_inverse(
            root.transformMatrix(relativeTo: nil) * transform
        )
        let anchor = editing ? rest[index] : markers[parent].position
        let pivot = simd_inverse(transform) * SIMD4(anchor, 1)
        func local(_ point: CGPoint) -> SIMD2<Float>? {
            guard let ray = content.ray(through: point, in: .local, to: .scene)
            else { return nil }
            let origin = inverse * SIMD4(ray.origin, 1)
            let direction = inverse * SIMD4(ray.direction, 0)
            guard abs(direction.z) > 0.0001 else { return nil }
            let p = origin + direction * ((pivot.z - origin.z) / direction.z)
            return SIMD2(p.x - pivot.x, p.y - pivot.y)
        }
        guard let a = local(from), let b = local(to) else { return clip }
        if editing {
            let delta = (b - a) / SIMD2(size.x, size.y)
            func coordinate(_ v: CGFloat) -> CGFloat {
                min(1.5, max(-0.5, snap ? (v * 100).rounded() / 100 : v))
            }
            let p = rig.joints[index]
            rig.joints[index] = CGPoint(
                x: coordinate(p.x + CGFloat(delta.x)),
                y: coordinate(p.y - CGFloat(delta.y))
            )
            result.edited = rig
        } else {
            let change =
                index == 0
                ? Float(to.x - from.x) * 0.01
                : atan2(a.x * b.y - a.y * b.x, simd_dot(a, b))
            let degrees =
                (clip.offsets[index] ?? 0) + Double(change) * 180 / .pi
            let wrapped = degrees - 360 * (degrees / 360).rounded()
            result.offsets[index] = snap ? (wrapped / 5).rounded() * 5 : wrapped
        }
        return result
    }
}

@available(iOS 18.0, *)
@MainActor
final class StudioProjection {
    var content: RealityViewCameraContent?
}
