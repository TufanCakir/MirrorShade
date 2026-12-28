import UIKit

nonisolated extension GameStudioEngine {
    // Estimate a front-facing skeleton from the occupied rows of a transparent drawing.
    @concurrent
    func suggestedRig() async throws -> SpriteRig {
        let bytes = try engine.raster(strokes, layers: engine.visible)
        let box = try artworkBounds(bytes)
        guard !box.isNull else { throw StudioError.empty }
        func span(_ fraction: CGFloat) -> (CGFloat, CGFloat) {
            let y = min(height - 1, Int(box.minY + fraction * box.height))
            let row = y * width * 4
            var l = 0
            var r = width - 1
            while l < width && bytes[row + 4 * l + 3] < 32 { l += 1 }
            while r > l && bytes[row + 4 * r + 3] < 32 { r -= 1 }
            if l >= r { return (box.minX, box.maxX) }
            return (CGFloat(l), CGFloat(r + 1))
        }
        var neck = 0.32
        var narrow = CGFloat.infinity
        for n in 18...68 {
            let y = Double(n) / 100
            let (l, r) = span(y)
            let score = r - l + abs(y - 0.33) * box.width * 0.22
            if score < narrow {
                narrow = score
                neck = y
            }
        }
        let (l, r) = span(neck * 0.54)
        let center = (l + r) / 2
        let hip = neck + (1 - neck) * 0.52
        let shoulder = neck + 0.07
        let (left, right) = span(shoulder)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(
                x: x / CGFloat(width),
                y: (box.minY + y * box.height) / CGFloat(height)
            )
        }
        func body(_ fraction: CGFloat, _ y: CGFloat) -> CGPoint {
            point(box.minX + fraction * box.width, y)
        }
        var rig = SpriteRig()
        rig.joints = [
            body(0.5, hip), body(0.5, neck), point(center, neck * 0.36),
            point(l + (r - l) * 0.32, neck * 0.5),
            point(l + (r - l) * 0.68, neck * 0.5),
            point(center, neck * 0.75),
        ]
        rig.parents = [0, 0, 1, 2, 2, 2]
        rig.angles = [0, 3, -7, 0, 0, 0]
        rig.bindings = [nil, .torso, .head, .leftEye, .rightEye, .mouth]
        rig.boundSide = engine.side
        for sign in [-1.0, 1.0] {
            let a = rig.joints.count
            let offset = min((right - left) * 0.34, box.width * 0.21)
            // Find the hand at the outside of the arm, even in a horizontal pose.
            let start = CGPoint(
                x: box.midX + sign * offset,
                y: box.minY + shoulder * box.height
            )
            var outer = 0.0
            var sumY = 0.0
            var samples = 0
            let y0 = Int(box.minY + neck * box.height)
            let y1 = min(
                height,
                Int(box.minY + min(0.94, hip + 0.13) * box.height)
            )
            for y in y0..<y1 {
                for x in Int(box.minX)..<Int(box.maxX)
                where bytes[(y * width + x) * 4 + 3] > 32 {
                    let distance = (CGFloat(x) + 0.5 - box.midX) * sign
                    if distance > outer {
                        outer = distance
                        sumY = 0
                        samples = 0
                    }
                    if distance == outer {
                        sumY += Double(y) + 0.5
                        samples += 1
                    }
                }
            }
            let end = CGPoint(
                x: box.midX + sign * outer,
                y: samples > 0 ? sumY / Double(samples) : start.y
            )
            func arm(_ t: CGFloat) -> CGPoint {
                CGPoint(
                    x: (start.x + (end.x - start.x) * t) / CGFloat(width),
                    y: (start.y + (end.y - start.y) * t) / CGFloat(height)
                )
            }
            rig.joints += [
                arm(0), arm(0.46), arm(0.78), arm(1),
                body(0.5 + sign * 0.11, hip),
                body(0.5 + sign * 0.13, (hip + 1) / 2),
                body(0.5 + sign * 0.15, 0.98),
            ]
            rig.parents?.append(contentsOf: [
                1, a, a + 1, a + 2, 0, a + 4, a + 5,
            ])
            rig.angles?.append(contentsOf: [
                0, sign * 12, sign * 18, sign * 6, 0, -sign * 8, sign * 12,
            ])
            let layers: [LayerKind?] =
                sign < 0
                ? [
                    nil, .leftArm, .leftForearm, .leftHand, nil, .leftThigh,
                    .leftShin,
                ]
                : [
                    nil, .rightArm, .rightForearm, .rightHand, nil, .rightThigh,
                    .rightShin,
                ]
            rig.bindings?.append(contentsOf: layers)
        }
        return rig
    }

    @concurrent
    func splitParts() async throws -> [Stroke] {
        let rig = options.rig
        guard let bindings = rig.bindings, bindings.count == rig.joints.count,
            let neck = bindings.firstIndex(of: .torso),
            bindings.contains(.head)
        else { throw StudioError.empty }
        let source = try engine.raster(strokes, layers: engine.visible)
        let box = try artworkBounds(source)
        guard !box.isNull else { throw StudioError.empty }
        let points = rig.pixels(CGSize(width: width, height: height))
        let faceHeight = max(1, points[neck].y - box.minY)
        let faceWidth = min(box.width, faceHeight * 1.7)
        let features: [LayerKind] = [.leftEye, .rightEye, .mouth]
        let limbs = bindings.indices.filter {
            guard let part = bindings[$0] else { return false }
            return !features.contains(part) && part != .head
        }
        let segments = limbs.map { (points[rig.parent($0)], points[$0], $0) }
        var labels = [UInt8](repeating: 255, count: width * height)
        guard let head = bindings.firstIndex(of: .head) else {
            throw StudioError.empty
        }
        for y in Int(box.minY)..<Int(box.maxY) {
            try Task.checkCancellation()
            for x in Int(box.minX)..<Int(box.maxX) {
                let i = y * width + x
                guard source[i * 4 + 3] != 0 else { continue }
                if CGFloat(y) < points[neck].y {
                    labels[i] = UInt8(head)
                    continue
                }
                let p = CGPoint(x: x, y: y)
                var nearest = CGFloat.infinity
                for (a, b, j) in segments {
                    let distance = SpriteRig.distanceSquared(p, a, b)
                    if distance < nearest {
                        nearest = distance
                        labels[i] = UInt8(j)
                    }
                }
            }
        }
        // Estimate face color from the perimeter around each pin. Separate contrasting ink only.
        var underpaint: [Int: [UInt8]] = [:]
        for feature in features {
            guard let j = bindings.firstIndex(of: feature) else { continue }
            let p = points[j]
            let rx = max(2, Int(faceWidth * (feature == .mouth ? 0.26 : 0.14)))
            let ry = max(2, Int(faceHeight * 0.105))
            let x0 = max(0, Int(p.x) - rx)
            let x1 = min(width - 1, Int(p.x) + rx)
            let y0 = max(0, Int(p.y) - ry)
            let y1 = min(height - 1, Int(p.y) + ry)
            guard x1 > x0, y1 > y0 else { continue }
            var samples: [Int] = []
            for x in x0...x1 {
                for y in [y0, y1] where labels[y * width + x] == head {
                    samples.append((y * width + x) * 4)
                }
            }
            guard !samples.isEmpty else { continue }
            let color = (0..<3).map { channel in
                samples.map { Int(source[$0 + channel]) }.sorted()[
                    samples.count / 2
                ]
            }
            for y in y0...y1 {
                for x in x0...x1 {
                    let i = y * width + x
                    guard labels[i] == head else { continue }
                    let delta =
                        abs(Int(source[4 * i]) - color[0])
                        + abs(Int(source[4 * i + 1]) - color[1])
                        + abs(Int(source[4 * i + 2]) - color[2])
                    if delta > 100 {
                        labels[i] = UInt8(j)
                        // A solid feature can cover replacement skin without changing the rest pose.
                        if source[4 * i + 3] == 255 {
                            underpaint[i] = color.map { UInt8($0) }
                        }
                    }
                }
            }
        }
        var result: [Stroke] = []
        for j in Set(labels).sorted() where j != 255 {
            try Task.checkCancellation()
            guard let layer = bindings[Int(j)] else { continue }
            var pixels = [UInt8](repeating: 0, count: source.count)
            for i in labels.indices where labels[i] == j {
                for c in 0..<4 { pixels[i * 4 + c] = source[i * 4 + c] }
            }
            if Int(j) == head {
                for (i, rgb) in underpaint {
                    for c in 0..<3 { pixels[4 * i + c] = rgb[c] }
                    pixels[4 * i + 3] = 255
                }
            }
            let png = try autoreleasepool { try engine.encode(&pixels) }
            result.append(
                Stroke(
                    side: engine.side,
                    layer: layer,
                    brush: .ink,
                    color: RGBA(r: 0, g: 0, b: 0),
                    width: 0,
                    opacity: 1,
                    hardness: 1,
                    points: [],
                    fillPNG: png
                )
            )
        }
        return result
    }
}
