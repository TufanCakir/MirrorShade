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
        let left = clip.skeleton == .drawing ? -w / 2 : lo.x
        let top = clip.skeleton == .drawing ? h / 2 : hi.y
        let joints = rig.joints.map {
            CGPoint(
                x: Double(left) + $0.x * Double(w),
                y: Double(top) - $0.y * Double(h)
            )
        }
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
        func matrix(_ p: CGPoint) -> String {
            "((1,0,0,0),(0,1,0,0),(0,0,1,0),(\(p.x),\(p.y),0,1))"
        }
        let local = ids.map { i in
            let parent = i == 0 ? CGPoint.zero : pivots[rig.parent(i)]
            return CGPoint(x: pivots[i].x - parent.x, y: pivots[i].y - parent.y)
        }
        let names = paths.map { "\"\($0)\"" }.joined(separator: ",")
        let translations = (0...24).map { frame in
            let values = ids.map { i in
                let y = local[i].y + (i == 0 ? clip.lift(frame) : 0)
                return "(\(local[i].x),\(y),0)"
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
        // Both sides of a column and the side walls share its four strongest influences.
        let reach = max(Double(unit), Double(min(w, h)) * rig.radius)
        var indices = [String]()
        var weights = [String]()
        for k in stride(from: 0, to: positions.count, by: 2) {
            if k % 1024 == 0 { try Task.checkCancellation() }
            let point = CGPoint(
                x: Double(positions[k].x),
                y: Double(positions[k].y)
            )
            var links: [(Int, Double)] = []
            var nearest = (0, Double.infinity)
            for i in ids.dropFirst() {
                let d = Double(
                    SpriteRig.distanceSquared(point, pivots[i], joints[i])
                ).squareRoot()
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
            indices.append(index + "," + index)
            weights.append(weight + "," + weight)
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
