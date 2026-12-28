import UIKit

nonisolated extension SpriteRig {
    var hasBindings: Bool { bindings?.contains { $0 != nil } == true }

    func boneName(_ index: Int) -> String? {
        guard let boneNames, boneNames.indices.contains(index) else {
            return nil
        }
        return boneNames[index]
    }

    mutating func renameBone(_ index: Int, to name: String) {
        guard joints.indices.contains(index) else { return }
        var names = joints.indices.map { boneName($0) }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        names[index] = trimmed.isEmpty ? nil : trimmed
        boneNames = names
    }

    func parent(_ index: Int) -> Int {
        guard index > 0 else { return 0 }
        if let parents, parents.indices.contains(index),
            (0..<index).contains(parents[index])
        {
            return parents[index]
        }
        return index - 1
    }

    func angle(_ index: Int) -> Double {
        if let angles, angles.indices.contains(index) { return angles[index] }
        return index == 1 ? upper : index == 2 ? lower : 0
    }

    mutating func normalize() {
        parents = joints.indices.map { parent($0) }
        angles = joints.indices.map { angle($0) }
        bindings = joints.indices.map { i in
            guard let bindings, bindings.indices.contains(i) else { return nil }
            return bindings[i]
        }
    }

    mutating func addChild(to index: Int) {
        guard joints.indices.contains(index), joints.count < 64 else { return }
        normalize()
        let p = joints[index]
        joints.append(CGPoint(x: p.x + (p.x > 0.8 ? -0.12 : 0.12), y: p.y))
        parents?.append(index)
        angles?.append(15)
        bindings?.append(nil)
    }

    mutating func removeLastBone() {
        guard joints.count > 2 else { return }
        normalize()
        joints.removeLast()
        if let boneNames {
            self.boneNames = Array(boneNames.prefix(joints.count))
        }
        parents?.removeLast()
        angles?.removeLast()
        bindings?.removeLast()
    }

    // Cyclic coordinate descent rotates a chain toward the dragged endpoint.
    // Stop at a branch so posing one arm does not swing the whole torso.
    mutating func reach(_ tip: Int, target: CGPoint, size: CGSize) {
        guard joints.indices.contains(tip), tip > 0 else { return }
        normalize()
        let rest = pixels(size)
        var chain: [Int] = []
        var index = tip
        while index > 0 {
            chain.append(index)
            let next = parent(index)
            if joints.indices.dropFirst().filter({ parent($0) == next }).count
                > 1
            {
                break
            }
            index = next
        }
        for _ in 0..<10 {
            for bone in chain {
                let transforms = pose(size: size, phase: 0.25)
                let end = rest[tip].applying(transforms[tip])
                if hypot(target.x - end.x, target.y - end.y) < 0.5 { return }
                let p = parent(bone)
                let pivot = rest[p].applying(transforms[p])
                let a = atan2(end.y - pivot.y, end.x - pivot.x)
                let b = atan2(target.y - pivot.y, target.x - pivot.x)
                let delta = atan2(sin(b - a), cos(b - a)) * 180 / .pi
                let value = angle(bone) + delta
                angles?[bone] = min(90, max(-90, value))
            }
        }
    }

    func pixels(_ size: CGSize) -> [CGPoint] {
        joints.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
    }

    // Rotate about the rest pivot, then inherit every ancestor's transform.
    func pose(size: CGSize, phase: Double) -> [CGAffineTransform] {
        let points = pixels(size)
        var result = [CGAffineTransform.identity]
        for i in joints.indices.dropFirst() {
            let p = parent(i)
            let pivot = points[p]
            let elastic = deformation == .elastic
            let time = phase * 2 * Double.pi
            let lag = elastic && p != 0 ? 0.32 : 0
            let swing = sin(time - lag) + sin(lag) * cos(2 * time)
            let radians = angle(i) * swing * .pi / 180
            let axis = atan2(points[i].y - pivot.y, points[i].x - pivot.x)
            let length = elastic ? 1 + (stretch ?? 0.18) * swing : 1
            let local = CGAffineTransform(translationX: pivot.x, y: pivot.y)
                .rotated(by: radians + axis)
                .scaledBy(x: length, y: 1)
                .rotated(by: -axis)
                .translatedBy(x: -pivot.x, y: -pivot.y)
            result.append(local.concatenating(result[p]))
        }
        return result
    }

    static func distanceSquared(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint)
        -> CGFloat
    {
        let x = b.x - a.x
        let y = b.y - a.y
        let t = min(
            1,
            max(
                0,
                ((p.x - a.x) * x + (p.y - a.y) * y) / max(0.0001, x * x + y * y)
            )
        )
        let dx = p.x - a.x - t * x
        let dy = p.y - a.y - t * y
        return dx * dx + dy * dy
    }

    func deform(_ grid: inout WarpState, size: CGSize, phase: Double) throws {
        let transforms = pose(size: size, phase: phase)
        let inverse = transforms.map { $0.inverted() }
        let rest = pixels(size)
        let posed = joints.indices.map { rest[$0].applying(transforms[$0]) }
        let reach = max(1, min(size.width, size.height) * radius)
        for i in grid.offsets.indices {
            if i % WarpState.stride == 0 { try Task.checkCancellation() }
            let point = WarpState.point(i)
            let p = CGPoint(x: point.x * size.width, y: point.y * size.height)
            var dx = 0.0
            var dy = 0.0
            var total = 0.0
            var strongest = 0.0
            for j in joints.indices.dropFirst() {
                let d = Self.distanceSquared(p, posed[parent(j)], posed[j])
                    .squareRoot()
                guard d < reach else { continue }
                let t = 1 - d / reach
                let influence = t * t * (3 - 2 * t)
                let weight = influence / (1 + d * d)
                let q = p.applying(inverse[j])
                dx += (q.x - p.x) * weight
                dy += (q.y - p.y) * weight
                total += weight
                strongest = max(strongest, influence)
            }
            if total > 0 {
                grid.offsets[i] = SIMD2(
                    Float(dx / total * strongest / size.width),
                    Float(dy / total * strongest / size.height)
                )
            }
        }
    }
}

nonisolated extension GameStudioEngine {
    func renderParts(phase: Double) throws -> Data {
        let rig = options.rig
        let size = CGSize(width: width, height: height)
        let transforms = rig.pose(size: size, phase: phase)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        try Task.checkCancellation()
        return UIGraphicsImageRenderer(size: size, format: format).pngData {
            context in
            let cg = context.cgContext
            for layer in LayerKind.allCases where engine.visible.contains(layer)
            {
                cg.saveGState()
                if let index = rig.bindings?.firstIndex(of: layer),
                    transforms.indices.contains(index)
                {
                    cg.concatenate(transforms[index])
                }
                for stroke in strokes
                where stroke.side == engine.side && stroke.layer == layer {
                    DrawingRenderer.draw(stroke, in: cg, size: size)
                }
                cg.restoreGState()
            }
        }
    }
}
