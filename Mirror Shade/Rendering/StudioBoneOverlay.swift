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
    private var styles: [Int] = []
    private let palettes = [
        [UIColor.black, .lightGray, .white],
        [.black, .systemOrange, .systemYellow],
        [.black, .systemGreen, .systemMint],
    ].map { colors in
        colors.map { tint in
            var material = UnlitMaterial(color: tint)
            // Render after the opaque backdrop and drawing, even when a bone
            // lies inside the model and depth testing is intentionally off.
            material.blending = .transparent(opacity: 0.999)
            material.readsDepth = false
            material.writesDepth = false
            return material
        }
    }

    private static func boneMesh() -> MeshResource {
        let ring: [SIMD3<Float>] = [
            [1, -0.28, 0], [0, -0.28, 1], [-1, -0.28, 0], [0, -0.28, -1],
        ]
        var vertices: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        var faces: [UInt32] = []
        // Inset each facet so the black edges stay attached as the bone rotates.
        func facet(
            _ a: SIMD3<Float>,
            _ b: SIMD3<Float>,
            _ c: SIMD3<Float>,
            _ shade: UInt32
        ) {
            let center = (a + b + c) / 3
            let base = UInt32(vertices.count)
            vertices += [a, b, c]
            vertices += [a, b, c].map { $0 + (center - $0) * 0.14 }
            for i in UInt32(0)..<3 {
                let x = base + i
                let y = base + (i + 1) % 3
                indices += [x, y, y + 3, x, y + 3, x + 3]
                faces += [0, 0]
            }
            indices += [base + 3, base + 4, base + 5]
            faces.append(shade)
        }
        for i in ring.indices {
            let a = ring[i]
            let b = ring[(i + 1) % 4]
            let shade = UInt32(1 + i % 2)
            facet(a, [0, 0.5, 0], b, shade)
            facet(a, b, [0, -0.5, 0], 3 - shade)
        }
        var descriptor = MeshDescriptor()
        descriptor.positions = MeshBuffers.Positions(vertices)
        descriptor.primitives = .triangles(indices)
        descriptor.materials = .perFace(faces)
        return (try? MeshResource.generate(from: [descriptor]))
            ?? .generateBox(size: 1)
    }

    func tPose(_ clip: StudioRig) -> StudioRig? {
        let rig = clip.rig
        guard clip.skeleton == .humanoid, rest.count == rig.joints.count else {
            return nil
        }
        var result = clip
        result.resetPose()
        var tilt: [Int: SIMD2<Double>] = [:]
        for role in [3, 4] {
            guard
                let i = rest.indices.first(where: {
                    (clip.roles?[$0] ?? $0) == role
                })
            else { return nil }
            let v = rest[i] - rest[rig.parent(i)]
            guard simd_length(v) > 0.00001 else { return nil }
            let sign: Float = role == 3 ? -1 : 1
            result.offsets[i] =
                Double(atan2(-sign * v.y, sign * v.x)) * 180 / .pi
            tilt[i] = [
                0, Double(atan2(sign * v.z, hypot(v.x, v.y))) * 180 / .pi,
            ]
        }
        result.tilt = tilt
        return result
    }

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
        let radius = max(0.001, max(size.x, size.y) * 0.012)
        let sphere = MeshResource.generateSphere(radius: radius)
        let bar = Self.boneMesh()
        styles = Array(repeating: -1, count: rest.count)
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
        editing: Bool,
        playing: Bool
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
            let moving =
                playing && simd_distance(markers[i].position, end) > 0.000001
            markers[i].position = end
            let length = simd_distance(start, end)
            links[i].isEnabled = length > 0.00001
            if length > 0.00001 {
                links[i].position = (start + end) / 2
                let radius = min(length * 0.14, max(size.x, size.y) * 0.032)
                links[i].scale = [radius, length, radius]
                links[i].orientation = simd_quatf(
                    from: [0, 1, 0],
                    to: (end - start) / length
                )
            }
            let style = moving ? 2 : (i == selection ? 1 : 0)
            if styles[i] != style {
                styles[i] = style
                markers[i].model?.materials = [palettes[style][2]]
                links[i].model?.materials = palettes[style]
            }
        }
        matrices = world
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
        // Keep depth fixed in front view. From the side or above, expose depth
        // and lock the axis facing the camera to avoid edge-on intersections.
        let facing = root.orientation(relativeTo: nil).inverse.act(
            SIMD3<Float>(0, 0, 1)
        )
        let fixedAxis =
            editing ? (0..<3).max { abs(facing[$0]) < abs(facing[$1]) } ?? 2 : 2
        func local(_ point: CGPoint) -> SIMD3<Float>? {
            guard let ray = content.ray(through: point, in: .local, to: .scene)
            else { return nil }
            let origin = inverse * SIMD4(ray.origin, 1)
            let direction = inverse * SIMD4(ray.direction, 0)
            guard abs(direction[fixedAxis]) > 0.0001 else { return nil }
            let distance =
                (pivot[fixedAxis] - origin[fixedAxis]) / direction[fixedAxis]
            let p = origin + direction * distance - pivot
            return SIMD3(p.x, p.y, p.z)
        }
        guard let a = local(from), let b = local(to) else { return clip }
        if editing {
            let delta = (b - a) / simd_max(size, SIMD3(repeating: 0.000001))
            func coordinate(_ v: CGFloat) -> CGFloat {
                min(1.5, max(-0.5, snap ? (v * 100).rounded() / 100 : v))
            }
            let p = rig.joints[index]
            rig.joints[index] = CGPoint(
                x: fixedAxis == 0 ? p.x : coordinate(p.x + CGFloat(delta.x)),
                y: fixedAxis == 1 ? p.y : coordinate(p.y - CGFloat(delta.y))
            )
            if fixedAxis != 2 {
                let depth = (clip.depths?[index] ?? 0) + delta.z
                let value = snap ? (depth * 100).rounded() / 100 : depth
                result.setDepth(index, min(0.5, max(-0.5, value)))
            }
            result.edited = rig
        } else {
            let change =
                index == 0
                ? Float(to.x - from.x) * 0.01
                : atan2(a.x * b.y - a.y * b.x, a.x * b.x + a.y * b.y)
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
