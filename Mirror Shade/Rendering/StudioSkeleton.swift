import CoreGraphics
import Foundation
import simd

nonisolated struct StudioSkeleton {
    let definition: String
    let binding: String

    init(
        _ clip: StudioRig,
        positions: [SIMD3<Float>],
        width: Int,
        height: Int,
        unit: Float
    ) throws {
        let rig = clip.rig
        guard (2...64).contains(rig.joints.count) else {
            throw DrawingUSDZ.Failure.rendering
        }
        var lo = positions[0]
        var hi = lo
        for p in positions {
            lo = simd_min(lo, p)
            hi = simd_max(hi, p)
        }
        // Saved 2D joints use canvas coordinates. Templates fit the visible bounds.
        let w = clip.skeleton == .drawing ? Float(width) * unit : hi.x - lo.x
        let h = clip.skeleton == .drawing ? Float(height) * unit : hi.y - lo.y
        let center =
            clip.skeleton == .drawing ? SIMD3<Float>.zero : (lo + hi) / 2
        let joints = clip.points(center: center, size: [w, h, hi.z - lo.z])
        let ids = joints.indices
        let pivots = ids.map { joints[rig.parent($0)] }
        var paths = [String]()
        for i in ids {
            let name = (rig.boneName(i) ?? "").filter {
                $0.isASCII && ($0.isLetter || $0.isNumber)
            }
            paths.append(
                (i == 0 ? "" : paths[rig.parent(i)] + "/") + "J\(i)_\(name)"
            )
        }
        func matrix(_ p: SIMD3<Float>) -> String {
            "((1,0,0,0),(0,1,0,0),(0,0,1,0),(\(p.x),\(p.y),\(p.z),1))"
        }
        let local = ids.map { i in
            let parent = i == 0 ? SIMD3<Float>.zero : pivots[rig.parent(i)]
            return pivots[i] - parent
        }
        let names = paths.map { "\"\($0)\"" }.joined(separator: ",")
        let translations = (0...24).map { frame in
            let values = ids.map { i in
                let y = local[i].y + (i == 0 ? Float(clip.lift(frame)) : 0)
                return "(\(local[i].x),\(y),\(local[i].z))"
            }
            return "\(frame): [\(values.joined(separator: ","))]"
        }
        let samples = (0...24).map { frame in
            let rotations = ids.map { i in
                let q = clip.rotation(i, phase: Double(frame) / 24, rig: rig)
                    .vector
                return "(\(q.w),\(q.x),\(q.y),\(q.z))"
            }
            return "\(frame): [\(rotations.joined(separator: ","))]"
        }
        definition = """
            def Skeleton "Rig" (
                prepend apiSchemas = ["SkelBindingAPI"]
            ) {
                uniform token[] joints = [\(names)]
                uniform matrix4d[] bindTransforms = [\(pivots.map(matrix).joined(separator: ","))]
                uniform matrix4d[] restTransforms = [\(local.map(matrix).joined(separator: ","))]
                rel skel:animationSource = </Drawing/Clip>
            }
            def SkelAnimation "Clip" {
                uniform token[] joints = [\(names)]
                float3[] translations.timeSamples = {
                    \(translations.joined(separator: ",\n"))
                }
                half3[] scales = [\(ids.map { _ in "(1,1,1)" }.joined(separator: ","))]
                quatf[] rotations.timeSamples = {
                    \(samples.joined(separator: ",\n"))
                }
            }
            """
        // Recompute the nearest four segments in 3D when a joint leaves the center plane.
        let reach = max(Double(unit), Double(min(w, h)) * rig.radius)
        var indices = [String]()
        var weights = [String]()
        let planar = joints.allSatisfy { $0.z == 0 }
        for k in stride(from: 0, to: positions.count, by: planar ? 2 : 1) {
            if k % 1024 == 0 { try Task.checkCancellation() }
            var point = positions[k]
            if planar { point.z = 0 }
            var links: [(Int, Double)] = []
            var nearest = (0, Double.infinity)
            for i in ids.dropFirst() {
                let segment = joints[i] - pivots[i]
                let delta = point - pivots[i]
                let t =
                    simd_dot(delta, segment)
                    / max(1e-12, simd_length_squared(segment))
                let d = Double(simd_length(delta - segment * min(1, max(0, t))))
                if d < nearest.1 { nearest = (i, d) }
                if d < reach {
                    let f = 1 - d / reach
                    links.append((i, f * f * (3 - 2 * f)))
                }
            }
            if links.isEmpty { links = [(nearest.0, 1)] }
            links.sort { $0.1 > $1.1 }
            while links.count < 4 { links.append((0, 0)) }
            let four = links.prefix(4)
            let total = four.reduce(0.0) { $0 + $1.1 }
            let index = four.map { String($0.0) }.joined(separator: ",")
            let weight = four.map { String(Float($0.1 / total)) }.joined(
                separator: ","
            )
            indices.append(planar ? index + "," + index : index)
            weights.append(planar ? weight + "," + weight : weight)
        }
        binding = """
            rel skel:skeleton = </Drawing/Rig>
            matrix4d primvars:skel:geomBindTransform = \(matrix(.zero))
            int[] primvars:skel:jointIndices = [\(indices.joined(separator: ","))] (
                elementSize = 4
                interpolation = "vertex"
            )
            float[] primvars:skel:jointWeights = [\(weights.joined(separator: ","))] (
                elementSize = 4
                interpolation = "vertex"
            )
            """
    }
}
