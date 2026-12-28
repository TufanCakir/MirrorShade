import UIKit

nonisolated enum SkinStyle: String, Codable, CaseIterable {
    case inferno, frost, toxic, cosmic, golden, diamond, ghost, shadow, cyber,
        rainbow, zombie, halloween

    var colors: [Int] {
        switch self {
        case .inferno: [0x390826, 0xf33b08, 0xffef66]
        case .frost: [0x123584, 0x55caff, 0xf3ffff]
        case .toxic: [0x1b3010, 0x71dd14, 0xe9ff56]
        case .cosmic: [0x100b40, 0x763abc, 0xfba2ff]
        case .golden: [0x5d2803, 0xe69d17, 0xfffbab]
        case .diamond: [0x365999, 0x91e2ef, 0xffffff]
        case .ghost: [0x425498, 0xacebfe, 0xffffff]
        case .shadow: [0x090714, 0x252044, 0xf759ff]
        case .cyber: [0x0c1130, 0x00bfa8, 0x96fff5]
        case .rainbow: [0xf53858, 0xffc334, 0x50e788, 0x44a5ff, 0xd951ff]
        case .zombie: [0x303328, 0x829e68, 0xd0d492]
        case .halloween: [0x211032, 0x993bb3, 0xff841b]
        }
    }
}

nonisolated enum Rarity: String, Codable, CaseIterable {
    case common, uncommon, rare, epic, legendary, mythic, secret
}

nonisolated struct SkinInfo: Codable, Equatable {
    let style: SkinStyle
    let rarity: Rarity
}

nonisolated enum ParticleStyle: String, CaseIterable {
    case fire, smoke, magic, ice
}

nonisolated struct SpriteRig: Codable, Equatable {
    var joints = [
        CGPoint(x: 0.5, y: 0.38), CGPoint(x: 0.68, y: 0.52),
        CGPoint(x: 0.79, y: 0.69),
    ]
    var boneNames: [String?]?
    var parents: [Int]?
    var angles: [Double]?
    var bindings: [LayerKind?]?
    var boundSide: CanvasSide?
    var pendingSplit: Bool?
    var deformation: RigDeformation?
    var stretch: Double?
    var cage: [CGPoint]?
    var upper = 18.0
    var lower = 38.0
    var radius = 0.18
}

nonisolated extension GameStudioEngine {
    func skinPixels(_ source: [UInt8]) throws -> [UInt8] {
        let stops = options.skin.colors.map { rgb in
            SIMD3<Double>(
                Double(rgb >> 16),
                Double((rgb >> 8) & 255),
                Double(rgb & 255)
            )
        }
        var result = source
        for y in 0..<height {
            try Task.checkCancellation()
            for x in 0..<width {
                let i = (y * width + x) * 4
                let alpha = Double(source[i + 3])
                guard alpha > 0 else { continue }
                let u = Double(x) / Double(width)
                let v = Double(y) / Double(height)
                let lum =
                    (Double(source[i]) * 0.299 + Double(source[i + 1]) * 0.587
                        + Double(source[i + 2]) * 0.114) / alpha
                var shade = 0.15 + lum * 0.68 + (1 - v) * 0.16
                let noise = sin(floor(u * 140) * 12.31 + floor(v * 140) * 81.17)
                switch options.skin {
                case .inferno:
                    shade +=
                        0.28 * sin(22 * u + 4 * sin(11 * v)) + 0.12
                        * sin(40 * v)
                case .frost: shade += 0.16 * cos(25 * (u + v)) + 0.08 * noise
                case .toxic:
                    shade += 0.22 * sin(32 * u + sin(7 * v)) * cos(v * 17)
                case .cosmic:
                    shade += noise > 0.998 ? 0.9 : 0.19 * sin(u * 8 + v * 12)
                case .golden: shade += 0.27 * cos(18 * v + 6 * u)
                case .diamond:
                    shade +=
                        0.28
                        * sin(floor((u + v) * 18) + floor((u - v) * 21) * 2.1)
                case .ghost: shade += 0.16 * sin(v * 16)
                case .shadow: shade = lum > 0.91 ? 1 : lum * 0.32
                case .cyber:
                    shade =
                        abs(sin(33 * u + floor(13 * v))) < 0.09
                        ? 1 : shade * 0.52
                case .rainbow:
                    shade = (u + v * 0.6).truncatingRemainder(dividingBy: 1)
                case .zombie: shade += noise * 0.12
                case .halloween: shade += 0.3 * sin(24 * u + 5 * v)
                }
                let t = min(1, max(0, shade)) * Double(stops.count - 1)
                let k = min(stops.count - 2, Int(t))
                let target =
                    stops[k] + (stops[k + 1] - stops[k]) * (t - Double(k))
                let opacity =
                    options.skin == .ghost ? 1 - options.strength * 0.55 : 1
                let a = Int((alpha * opacity).rounded())
                result[i + 3] = UInt8(a)
                for c in 0..<3 {
                    let old = Double(source[i + c])
                    let mixed =
                        old + (target[c] * alpha / 255 - old) * options.strength
                    result[i + c] = UInt8(
                        clamping: min(a, Int((mixed * opacity).rounded()))
                    )
                }
            }
        }
        return result
    }

    // Each particle starts at a different phase and returns seamlessly to the emitter.
    func particlePixels(_ source: [UInt8], phase: Double) throws -> [UInt8] {
        var result = source
        try result.withUnsafeMutableBytes { raw in
            let cg = try engine.bitmap(raw.baseAddress, width, height)
            cg.translateBy(x: 0, y: CGFloat(height))
            cg.scaleBy(x: 1, y: -1)
            let size = Double(min(width, height))
            for n in 0..<48 {
                let id = Double(n)
                let t = (id / 48 + phase).truncatingRemainder(dividingBy: 1)
                let spread = sin(id * 178.77)
                let drift = spread * (0.06 + 0.19 * t) + 0.035 * sin(t * 9 + id)
                let x =
                    options.emitter.x * Double(width) + drift * size
                    * options.strength
                let y =
                    options.emitter.y * Double(height) - t * size
                    * options.strength * (0.6 + 0.27 * cos(id))
                let r = max(0.5, size * (0.018 + 0.01 * sin(id * 3)))
                cg.saveGState()
                cg.translateBy(x: x, y: y)
                cg.setAlpha(sin(t * .pi))
                switch options.particle {
                case .fire, .smoke:
                    let smoke = options.particle == .smoke
                    let radius = r * (smoke ? 1.5 + 3 * t : 2.5 * (1 - t))
                    let color =
                        smoke
                        ? UIColor(white: 0.65, alpha: 0.45)
                        : UIColor(
                            red: 1,
                            green: 0.88 - 0.8 * t,
                            blue: 0.04,
                            alpha: 1
                        )
                    if let gradient = CGGradient(
                        colorsSpace: CGColorSpaceCreateDeviceRGB(),
                        colors: [
                            color.cgColor, color.withAlphaComponent(0).cgColor,
                        ] as CFArray,
                        locations: [0, 1]
                    ) {
                        cg.drawRadialGradient(
                            gradient,
                            startCenter: .zero,
                            startRadius: 0,
                            endCenter: .zero,
                            endRadius: radius,
                            options: []
                        )
                    }
                case .magic, .ice:
                    cg.rotate(by: t * 4 + id)
                    let ice = options.particle == .ice
                    cg.setStrokeColor(
                        (ice ? UIColor.cyan : UIColor.systemPurple).cgColor
                    )
                    cg.setLineWidth(r * 0.24)
                    for _ in 0..<(ice ? 3 : 2) {
                        cg.move(to: CGPoint(x: -r, y: 0))
                        cg.addLine(to: CGPoint(x: r, y: 0))
                        cg.strokePath()
                        cg.rotate(by: .pi / (ice ? 3 : 2))
                    }
                    cg.setFillColor(UIColor.white.cgColor)
                    cg.fillEllipse(
                        in: CGRect(
                            x: -r / 4,
                            y: -r / 4,
                            width: r / 2,
                            height: r / 2
                        )
                    )
                }
                cg.restoreGState()
            }
        }
        return result
    }

    // Two linked bones. Invert the child's rotation before the parent's rotation.
    func rigPose(_ grid: inout WarpState, phase: Double) throws {
        let rig = options.rig
        if rig.parents != nil {
            try rig.deform(
                &grid,
                size: CGSize(width: width, height: height),
                phase: phase
            )
            return
        }
        guard rig.joints.count == 3 else { return }
        let w = Double(width)
        let h = Double(height)
        let points = rig.joints.map { SIMD2<Double>($0.x * w, $0.y * h) }
        let root = points[0]
        func rotate(
            _ p: SIMD2<Double>,
            around center: SIMD2<Double>,
            by a: Double
        ) -> SIMD2<Double> {
            let d = p - center
            return center
                + SIMD2(
                    d.x * cos(a) - d.y * sin(a),
                    d.x * sin(a) + d.y * cos(a)
                )
        }
        let a = rig.upper * .pi / 180 * sin(phase * 2 * .pi)
        let b = rig.lower * .pi / 180 * sin(phase * 2 * .pi)
        let elbow = rotate(points[1], around: root, by: a)
        let tip = rotate(
            rotate(points[2], around: root, by: a),
            around: elbow,
            by: b
        )
        let radius = max(1, min(w, h) * rig.radius)
        func weight(
            _ p: SIMD2<Double>,
            _ start: SIMD2<Double>,
            _ end: SIMD2<Double>
        ) -> Double {
            let d = end - start
            let e = p - start
            let t = min(
                1,
                max(
                    0,
                    (d.x * e.x + d.y * e.y) / max(0.01, d.x * d.x + d.y * d.y)
                )
            )
            let dist = e - d * t
            let f = max(0, 1 - hypot(dist.x, dist.y) / radius)
            return f * f * (3 - 2 * f)
        }
        for i in grid.offsets.indices {
            if i % WarpState.stride == 0 { try Task.checkCancellation() }
            let point = WarpState.point(i)
            let p = SIMD2<Double>(point.x * w, point.y * h)
            let child = weight(p, elbow, tip)
            let parent = max(child, weight(p, root, elbow))
            let q = rotate(
                rotate(p, around: elbow, by: -b * child),
                around: root,
                by: -a * parent
            )
            grid.offsets[i] = SIMD2(
                Float((q.x - p.x) / w),
                Float((q.y - p.y) / h)
            )
        }
    }
}
