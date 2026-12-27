import UIKit

nonisolated enum GameShape: String, Codable, CaseIterable {
    case triangle, circle, ellipse, square, rectangle, capsule, diamond
    case pentagon, hexagon, octagon, star, heart, cylinder, arrow
}

nonisolated extension BrushKind {
    var isMaterial: Bool {
        switch self {
        case .fire, .ice, .smoke, .magic, .grass, .stone, .lava, .fur: true
        default: false
        }
    }

    var isSpecial: Bool {
        switch self {
        case .drip, .web, .plasma, .crystal, .galaxy, .bubble, .vine, .cable,
            .explosion, .specter, .alien, .metal, .mushroom, .stardust, .brick:
            true
        default: false
        }
    }

    var isGameTool: Bool {
        isSpecial || isMaterial || self == .shape || self == .slime
            || self == .lightning
            || self == .pixel
    }
}

// One geometry description drives the canvas, export, bucket sampling and eraser.
nonisolated enum GameToolRenderer {
    private struct Part {
        let path: CGPath
        let width: CGFloat
        let color: UIColor
    }

    static func draw(_ stroke: Stroke, in cg: CGContext, size: CGSize) {
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.setLineJoin(.round)
        cg.setLineCap(.round)
        cg.setShouldAntialias(stroke.brush != .pixel)
        cg.setAlpha(stroke.opacity * stroke.color.a)
        cg.beginTransparencyLayer(auxiliaryInfo: nil)
        for part in parts(stroke, size: size) {
            cg.addPath(part.path)
            if part.width == 0 {
                cg.setFillColor(part.color.cgColor)
                cg.fillPath()
            } else {
                cg.setStrokeColor(part.color.cgColor)
                cg.setLineWidth(part.width)
                cg.strokePath()
            }
        }
        cg.endTransparencyLayer()
    }

    static func hit(
        _ stroke: Stroke,
        size: CGSize,
        at point: CGPoint,
        tolerance: CGFloat
    ) -> Bool {
        parts(stroke, size: size).contains { part in
            if part.width == 0 && part.path.contains(point) { return true }
            return part.path.copy(
                strokingWithWidth: part.width + 2 * tolerance,
                lineCap: .round,
                lineJoin: .round,
                miterLimit: 1
            ).contains(point)
        }
    }

    private static func special(
        _ brush: BrushKind,
        _ points: [CGPoint],
        _ w: CGFloat,
        _ tint: UIColor
    ) -> [Part] {
        guard let start = points.first else { return [] }
        let base = CGMutablePath()
        let detail = CGMutablePath()
        let gloss = CGMutablePath()
        let dark = UIColor(white: 0.09, alpha: 1)
        var colors: [UIColor] = [tint, dark, .white]
        var widths: [CGFloat] = [0, 0, 0]
        if [.plasma, .specter, .metal, .cable, .vine, .galaxy].contains(brush) {
            base.addLines(between: points)
            widths[0] = w
            if points.count == 1 { base.addLine(to: start) }
        }
        let spacing =
            w * (brush == .stardust ? 0.32 : brush == .explosion ? 2 : 1.05)
        var index = 0
        func stamp(_ center: CGPoint, angle: CGFloat) {
            let v = 0.5 + 0.5 * sin(Double(index) * 13.83)
            let sign: CGFloat = index.isMultiple(of: 2) ? 1 : -1
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: center.x + x * w, y: center.y + y * w)
            }
            func dot(
                _ path: CGMutablePath,
                _ x: CGFloat,
                _ y: CGFloat,
                _ r: CGFloat
            ) {
                path.addEllipse(
                    in: CGRect(
                        origin: p(x - r, y - r),
                        size: CGSize(width: 2 * r * w, height: 2 * r * w)
                    )
                )
            }
            func poly(_ path: CGMutablePath, _ vertices: [CGPoint]) {
                path.addLines(between: vertices)
                path.closeSubpath()
            }
            switch brush {
            case .drip:
                let y = 0.4 + v
                base.move(to: p(0, -0.5))
                base.addCurve(
                    to: p(0, y),
                    control1: p(-0.2, 0),
                    control2: p(-0.66, y)
                )
                base.addCurve(
                    to: p(0, -0.5),
                    control1: p(0.66, y),
                    control2: p(0.2, 0)
                )
                dot(gloss, -0.1, y - 0.18, 0.07)
            case .web:
                widths[0] = w * 0.055
                for n in 0..<8 {
                    let a = Double(n) * .pi / 4
                    base.move(to: center)
                    base.addLine(to: p(cos(a), sin(a)))
                    for radius in [0.35, 0.65, 0.95] {
                        base.move(to: p(cos(a) * radius, sin(a) * radius))
                        base.addQuadCurve(
                            to: p(
                                cos(a + .pi / 4) * radius,
                                sin(a + .pi / 4) * radius
                            ),
                            control: p(
                                cos(a + .pi / 8) * radius * 0.68,
                                sin(a + .pi / 8) * radius * 0.68
                            )
                        )
                    }
                }
            case .crystal:
                let tip = p(v - 0.5, -1.3)
                poly(
                    base,
                    [
                        tip, p(0.5, -0.25), p(0.25, 0.5), p(-0.35, 0.45),
                        p(-0.5, -0.3),
                    ]
                )
                poly(detail, [tip, p(0.5, -0.25), p(0.25, 0.5), center])
                poly(gloss, [tip, p(-0.5, -0.3), p(-0.15, -0.2)])
                colors = [
                    tint, .black.withAlphaComponent(0.35),
                    .white.withAlphaComponent(0.72),
                ]
            case .galaxy, .stardust:
                if brush == .galaxy {
                    widths[0] = w * 1.8
                    colors = [
                        UIColor(red: 0.13, green: 0.06, blue: 0.29, alpha: 1),
                        .systemPurple, .white,
                    ]
                    dot(detail, 0, sign * v * 0.41, 0.34)
                } else {
                    dot(base, 0, sign * v, 0.16)
                }
                for n in 1...8 {
                    let a = CGFloat(index * 9 + n) * 2.4
                    dot(
                        gloss,
                        cos(a) * v,
                        sin(a) * CGFloat(n) / 8,
                        0.024 + 0.008 * CGFloat(n)
                    )
                }
            case .bubble:
                let r = 0.28 + v * 0.32
                colors = [tint.withAlphaComponent(0.18), tint, .white]
                widths[1] = w * 0.06
                dot(base, 0, 0, r)
                dot(detail, 0, 0, r)
                dot(gloss, -r * 0.37, -r * 0.45, r * 0.17)
            case .vine:
                widths[0] = w * 0.15
                let a = angle + sign * 1.1
                let tip = p(cos(a), sin(a))
                detail.move(to: center)
                detail.addQuadCurve(
                    to: tip,
                    control: p(cos(a + 0.9) * 0.72, sin(a + 0.9) * 0.72)
                )
                detail.addQuadCurve(
                    to: center,
                    control: p(cos(a - 0.9) * 0.72, sin(a - 0.9) * 0.72)
                )
                colors[1] = .systemGreen
                widths[2] = w * 0.035
                gloss.move(to: center)
                gloss.addLine(to: tip)
            case .explosion:
                for n in 0..<24 {
                    let a = CGFloat(n) * .pi / 12
                    let r =
                        n.isMultiple(of: 2) ? 1 + 0.32 * sin(a * 5 + v) : 0.52
                    let tip = p(cos(a) * r, sin(a) * r)
                    if n == 0 {
                        base.move(to: tip)
                    } else {
                        base.addLine(to: tip)
                    }
                }
                base.closeSubpath()
                dot(detail, 0, 0, 0.5)
                dot(gloss, 0, 0, 0.29)
                colors = [.systemRed, .orange, .yellow]
            case .alien:
                dot(base, 0, 0, 0.68)
                dot(detail, 0, 0, 0.36)
                dot(gloss, 0, -0.08, 0.15)
                for n in 0..<6 {
                    let a = CGFloat(n) * .pi / 3 + v
                    dot(detail, cos(a) * 0.49, sin(a) * 0.49, 0.06)
                }
            case .mushroom:
                base.addRoundedRect(
                    in: CGRect(
                        origin: p(-0.14, 0),
                        size: CGSize(width: w * 0.28, height: w * 0.68)
                    ),
                    cornerWidth: w * 0.12,
                    cornerHeight: w * 0.12
                )
                detail.move(to: p(-0.57, 0.1))
                detail.addCurve(
                    to: p(0.57, 0.1),
                    control1: p(-0.5, -0.9),
                    control2: p(0.5, -0.9)
                )
                detail.closeSubpath()
                colors = [.systemYellow, tint, .white]
                dot(gloss, -0.18, -0.24, 0.11)
                dot(gloss, 0.21, -0.12, 0.08)
            case .brick:
                let rect = CGRect(
                    origin: p(-0.525, -0.32),
                    size: CGSize(width: w * 1.05, height: w * 0.64)
                )
                base.addRect(rect)
                detail.addRect(rect.insetBy(dx: w * 0.045, dy: w * 0.045))
                colors = [dark, tint, .white.withAlphaComponent(0.4)]
                widths[2] = w * 0.05
                gloss.move(to: p(-0.4, -0.21))
                gloss.addLine(to: p(0.4, -0.21))
            case .plasma, .specter, .metal, .cable:
                if brush == .plasma || brush == .specter {
                    colors = [
                        tint.withAlphaComponent(0.2),
                        tint.withAlphaComponent(0.7), .white,
                    ]
                    widths = [w * 1.45, w * 0.68, w * 0.13]
                    dot(gloss, 0, sign * v * 0.6, 0.04)
                } else {
                    colors = [
                        dark, brush == .metal ? .gray : tint,
                        .white.withAlphaComponent(0.8),
                    ]
                    widths = [w, w * 0.8, w * 0.13]
                    if brush == .cable {
                        gloss.move(to: p(-sin(angle) * 0.42, cos(angle) * 0.42))
                        gloss.addLine(
                            to: p(sin(angle) * 0.42, -cos(angle) * 0.42)
                        )
                    }
                }
            default: break
            }
            index += 1
        }
        stamp(start, angle: 0)
        var next = spacing
        for (a, b) in zip(points, points.dropFirst()) {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let length = hypot(dx, dy)
            guard length > 0 else { continue }
            while next <= length {
                stamp(
                    CGPoint(
                        x: a.x + dx * next / length,
                        y: a.y + dy * next / length
                    ),
                    angle: atan2(dy, dx)
                )
                next += spacing
            }
            next -= length
        }
        if [.plasma, .specter, .metal, .cable].contains(brush) {
            detail.addLines(between: points)
            gloss.addLines(
                between: points.enumerated().map { n, p in
                    let offset =
                        brush == .plasma
                        ? sin(CGFloat(n) * 1.6) * 0.21
                        : brush == .specter ? 0.35 : -0.21
                    return CGPoint(x: p.x, y: p.y + offset * w)
                }
            )
            if brush == .specter { colors[1] = .cyan.withAlphaComponent(0.38) }
        }
        let paths = [base, detail, gloss]
        return paths.indices.map {
            Part(path: paths[$0], width: widths[$0], color: colors[$0])
        }
    }

    private static func parts(_ stroke: Stroke, size: CGSize) -> [Part] {
        // Build directional tools in their original orientation, then rotate the entire path.
        if var orientation = stroke.toolOrientation,
            let anchor = stroke.points.first
        {
            let origin = CGPoint(
                x: anchor.x * size.width,
                y: anchor.y * size.height
            )
            let mapped = origin.applying(orientation)
            orientation.tx = origin.x - mapped.x
            orientation.ty = origin.y - mapped.y
            let inverse = orientation.inverted()
            var source = stroke
            source.toolOrientation = nil
            source.points = stroke.points.map {
                let p = CGPoint(x: $0.x * size.width, y: $0.y * size.height)
                    .applying(inverse)
                return CGPoint(x: p.x / size.width, y: p.y / size.height)
            }
            return parts(source, size: size).map {
                Part(
                    path: $0.path.copy(using: &orientation) ?? $0.path,
                    width: $0.width,
                    color: $0.color
                )
            }
        }
        let points = stroke.points.map {
            CGPoint(x: $0.x * size.width, y: $0.y * size.height)
        }
        guard let start = points.first, let end = points.last else { return [] }
        let width = max(0.1, stroke.width * size.width)
        let color = stroke.color.uiColor.withAlphaComponent(1)
        if stroke.brush.isSpecial {
            return special(stroke.brush, points, width, color)
        }
        if stroke.brush.isMaterial {
            return material(
                stroke.brush,
                points: points,
                width: width,
                tint: color
            )
        }
        if let shape = stroke.shape {
            guard points.count > 1 else { return [] }
            return figure(shape, start, end, width, color, stroke.filled)
        }

        let body = CGMutablePath()
        let accents = CGMutablePath()
        let shine = CGMutablePath()
        let dark = stroke.color.celShadow.uiColor.withAlphaComponent(1)
        func dot(_ p: CGPoint, _ radius: CGFloat, _ path: CGMutablePath) {
            path.addEllipse(
                in: CGRect(
                    x: p.x - radius,
                    y: p.y - radius,
                    width: 2 * radius,
                    height: 2 * radius
                )
            )
        }
        if stroke.brush == .pixel {
            // Traverse grid cells even when a fast drag skips several pixels.
            func cell(_ p: CGPoint) -> CGPoint {
                CGPoint(x: floor(p.x / width), y: floor(p.y / width))
            }
            var last = cell(start)
            body.addRect(
                CGRect(
                    x: last.x * width,
                    y: last.y * width,
                    width: width,
                    height: width
                )
            )
            for p in points.dropFirst() {
                let next = cell(p)
                let dx = next.x - last.x
                let dy = next.y - last.y
                let steps = Int(max(abs(dx), abs(dy)))
                guard steps > 0 else { continue }
                for n in 1...steps {
                    let t = CGFloat(n) / CGFloat(steps)
                    body.addRect(
                        CGRect(
                            x: (last.x + dx * t).rounded() * width,
                            y: (last.y + dy * t).rounded() * width,
                            width: width,
                            height: width
                        )
                    )
                }
                last = next
            }
            return [Part(path: body, width: 0, color: color)]
        }

        // Arc-length spacing keeps effects stable across input speeds and redraws.
        let slime = stroke.brush == .slime
        let spacing = width * (slime ? 1.65 : 0.9)
        var remaining = spacing
        var index = 0
        body.move(to: start)
        if slime { body.addLines(between: points) }
        dot(start, width * 0.5, accents)
        for (a, b) in zip(points, points.dropFirst()) {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let length = hypot(dx, dy)
            guard length > 0 else { continue }
            while remaining <= length {
                let t = remaining / length
                let p = CGPoint(x: a.x + dx * t, y: a.y + dy * t)
                let variation = 0.5 + 0.5 * sin(CGFloat(index) * 7.31 + 1)
                if slime {
                    let r = width * (0.18 + 0.12 * variation)
                    let bottom = p.y + width * (0.65 + 1.25 * variation)
                    accents.move(to: CGPoint(x: p.x - width * 0.48, y: p.y))
                    accents.addQuadCurve(
                        to: CGPoint(x: p.x - r, y: bottom),
                        control: CGPoint(
                            x: p.x - r * 0.55,
                            y: p.y + width * 0.5
                        )
                    )
                    accents.addLine(to: CGPoint(x: p.x + r, y: bottom))
                    accents.addQuadCurve(
                        to: CGPoint(x: p.x + width * 0.48, y: p.y),
                        control: CGPoint(
                            x: p.x + r * 0.55,
                            y: p.y + width * 0.5
                        )
                    )
                    accents.closeSubpath()
                    dot(CGPoint(x: p.x, y: bottom), r, accents)
                    dot(
                        CGPoint(x: p.x - r * 0.35, y: bottom - r * 0.3),
                        r * 0.29,
                        shine
                    )
                } else {
                    let jitter =
                        (index.isMultiple(of: 2) ? 1.0 : -1.0) * width
                        * (0.3 + variation)
                    let vertex = CGPoint(
                        x: p.x - dy / length * jitter,
                        y: p.y + dx / length * jitter
                    )
                    body.addLine(to: vertex)
                    if index.isMultiple(of: 3) {
                        shine.move(to: vertex)
                        shine.addLine(
                            to: CGPoint(
                                x: vertex.x - dy / length * jitter * 1.8,
                                y: vertex.y + dx / length * jitter * 1.8
                            )
                        )
                    }
                }
                index += 1
                remaining += spacing
            }
            remaining -= length
        }
        if slime {
            dot(end, width * 0.56, accents)
            dot(
                CGPoint(x: start.x - width * 0.14, y: start.y - width * 0.2),
                width * 0.12,
                shine
            )
            let gloss = CGMutablePath()
            gloss.addLines(
                between: points.map { CGPoint(x: $0.x, y: $0.y - width * 0.24) }
            )
            return [
                Part(path: body, width: width * 1.12, color: dark),
                Part(path: body, width: width, color: color),
                Part(path: accents, width: 0, color: color),
                Part(
                    path: gloss,
                    width: width * 0.12,
                    color: .white.withAlphaComponent(0.52)
                ),
                Part(
                    path: shine,
                    width: 0,
                    color: .white.withAlphaComponent(0.8)
                ),
            ]
        }
        body.addLine(to: end)
        return [
            Part(
                path: body,
                width: width,
                color: color.withAlphaComponent(0.25)
            ),
            Part(path: body, width: width * 0.48, color: color),
            Part(path: shine, width: width * 0.17, color: color),
            Part(path: body, width: width * 0.14, color: .white),
        ]
    }

    // Stamp by distance, with a repeatable sequence for previews, reloads and exports.
    private static func material(
        _ brush: BrushKind,
        points: [CGPoint],
        width: CGFloat,
        tint: UIColor
    ) -> [Part] {
        guard let start = points.first else { return [] }
        let base = CGMutablePath()
        let middle = CGMutablePath()
        let light = CGMutablePath()
        var seed: UInt64 = 317
        func random() -> CGFloat {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            return CGFloat(seed >> 40) / 16_777_216
        }
        let spacing =
            width * (brush == .magic ? 0.85 : brush == .fur ? 0.1 : 0.32)
        func stamp(_ center: CGPoint, _ angle: CGFloat) {
            let r = width * (0.32 + random() * 0.28)
            let x = center.x + (random() - 0.5) * width * 0.45
            let y = center.y + (random() - 0.5) * width * 0.45
            func p(_ a: CGFloat, _ b: CGFloat) -> CGPoint {
                CGPoint(x: x + a * r, y: y + b * r)
            }
            func dot(
                _ path: CGMutablePath,
                _ a: CGFloat,
                _ b: CGFloat,
                _ size: CGFloat
            ) {
                path.addEllipse(
                    in: CGRect(
                        x: x + (a - size) * r,
                        y: y + (b - size) * r,
                        width: 2 * r * size,
                        height: 2 * r * size
                    )
                )
            }
            func polygon(_ path: CGMutablePath, _ vertices: [CGPoint]) {
                path.addLines(between: vertices)
                path.closeSubpath()
            }
            switch brush {
            case .fire:
                for (path, scale) in [
                    (base, CGFloat(1)), (middle, 0.67), (light, 0.33),
                ] {
                    path.move(to: p(0, 0.5 * scale))
                    path.addCurve(
                        to: p(0.45 * scale, -2.4 * scale),
                        control1: p(-1.7 * scale, 0),
                        control2: p(0.6 * scale, -1.2 * scale)
                    )
                    path.addCurve(
                        to: p(0, 0.5 * scale),
                        control1: p(0.1 * scale, -1.2 * scale),
                        control2: p(1.7 * scale, 0)
                    )
                    path.closeSubpath()
                }
                dot(middle, random() * 2 - 1, -2 - random(), 0.1)
            case .ice:
                let tip = p(random() - 0.5, -1.8)
                polygon(base, [p(-0.65, 0), tip, p(0.7, 0), p(0, 0.8)])
                polygon(middle, [p(-0.65, 0), tip, p(0, 0.3)])
                polygon(light, [tip, p(0, 0.3), p(0.18, 0)])
            case .smoke:
                dot(base, 0, 0, 1)
                dot(middle, -0.5, -0.7, 0.86)
                dot(light, random() - 0.5, -1.4, 0.58)
            case .magic:
                dot(base, 0, 0, 1.15)
                polygon(
                    middle,
                    [
                        p(0, -1), p(0.2, -0.2), p(0.9, 0), p(0.2, 0.2),
                        p(0, 1), p(-0.2, 0.2), p(-0.9, 0), p(-0.2, -0.2),
                    ]
                )
                dot(light, 0, 0, 0.19)
                dot(light, random() * 3 - 1.5, random() * 3 - 1.5, 0.12)
            case .grass:
                for path in [base, middle, light] {
                    let a = random() - 0.5
                    path.move(to: p(a - 0.2, 0.5))
                    path.addQuadCurve(
                        to: p(a * 2, -0.6 - random() * 1.4),
                        control: p(a - 0.24, -0.5)
                    )
                    path.addLine(to: p(a + 0.17, 0.5))
                    path.closeSubpath()
                }
            case .stone, .lava:
                let a = random() * 0.4
                dot(base, 0, 0, 1)
                polygon(
                    middle,
                    [
                        p(-0.76, -0.3), p(-0.3, -0.75), p(0.64, -0.5),
                        p(0.76, a), p(0.25, 0.68), p(-0.62, 0.45),
                    ]
                )
                polygon(
                    light,
                    [
                        p(-0.76, -0.3), p(-0.3, -0.75), p(0.64, -0.5),
                        p(-0.14, -0.36),
                    ]
                )
            case .fur:
                let a = angle + (random() - 0.5) * 0.85
                let path =
                    random() < 0.5 ? base : random() < 0.7 ? middle : light
                polygon(
                    path,
                    [
                        p(-sin(a) * 0.27, cos(a) * 0.27),
                        p(cos(a) * 2.4, sin(a) * 2.4),
                        p(sin(a) * 0.27, -cos(a) * 0.27),
                    ]
                )
            default: break
            }
        }
        stamp(start, 0)
        var remaining = spacing
        for (a, b) in zip(points, points.dropFirst()) {
            let dx = b.x - a.x
            let dy = b.y - a.y
            let length = hypot(dx, dy)
            guard length > 0 else { continue }
            while remaining <= length {
                let t = remaining / length
                stamp(CGPoint(x: a.x + dx * t, y: a.y + dy * t), atan2(dy, dx))
                remaining += spacing
            }
            remaining -= length
        }
        let palette: [UIColor]
        switch brush {
        case .fire: palette = [.red, .orange, .yellow]
        case .ice: palette = [.systemBlue, .cyan, .white]
        case .smoke:
            palette = [
                tint.withAlphaComponent(0.36), .gray.withAlphaComponent(0.32),
                .white.withAlphaComponent(0.22),
            ]
        case .magic: palette = [tint.withAlphaComponent(0.2), tint, .white]
        case .grass:
            palette = [
                UIColor(red: 0.08, green: 0.32, blue: 0.12, alpha: 1),
                .systemGreen, .systemMint,
            ]
        case .stone: palette = [.darkGray, .gray, .lightGray]
        case .lava: palette = [.orange, UIColor(white: 0.13, alpha: 1), .red]
        default:
            palette = [
                tint, .black.withAlphaComponent(0.32),
                .white.withAlphaComponent(0.36),
            ]
        }
        return zip([base, middle, light], palette).map {
            Part(path: $0, width: 0, color: $1)
        }
    }

    private static func figure(
        _ kind: GameShape,
        _ a: CGPoint,
        _ b: CGPoint,
        _ width: CGFloat,
        _ color: UIColor,
        _ solid: Bool
    ) -> [Part] {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let free = [.rectangle, .ellipse, .capsule, .cylinder, .arrow].contains(
            kind
        )
        let side = max(abs(dx), abs(dy))
        let w = free ? max(abs(dx), width) : side
        let h = free ? max(abs(dy), width) : side
        let rect = CGRect(
            x: dx < 0 ? a.x - w : a.x,
            y: dy < 0 ? a.y - h : a.y,
            width: w,
            height: h
        )
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + w * x, y: rect.minY + h * y)
        }
        let path = CGMutablePath()
        var extra: [Part] = []
        switch kind {
        case .circle, .ellipse: path.addEllipse(in: rect)
        case .square, .rectangle: path.addRect(rect)
        case .capsule:
            let r = min(w, h) / 2
            path.addRoundedRect(in: rect, cornerWidth: r, cornerHeight: r)
        case .cylinder:
            path.move(to: p(0, 0.15))
            path.addCurve(
                to: p(1, 0.15),
                control1: p(0, -0.05),
                control2: p(1, -0.05)
            )
            path.addLine(to: p(1, 0.85))
            path.addCurve(
                to: p(0, 0.85),
                control1: p(1, 1.05),
                control2: p(0, 1.05)
            )
            path.closeSubpath()
            let rim = CGMutablePath()
            rim.move(to: p(0, 0.15))
            rim.addCurve(
                to: p(1, 0.15),
                control1: p(0, 0.35),
                control2: p(1, 0.35)
            )
            if solid { rim.closeSubpath() }
            extra.append(
                Part(
                    path: solid
                        ? CGPath(
                            ellipseIn: CGRect(
                                x: rect.minX,
                                y: rect.minY,
                                width: w,
                                height: h * 0.3
                            ),
                            transform: nil
                        ) : rim,
                    width: solid ? 0 : width,
                    color: solid ? .white.withAlphaComponent(0.3) : color
                )
            )
        case .heart:
            path.move(to: p(0.5, 1))
            path.addCurve(
                to: p(0.5, 0.19),
                control1: p(-0.49, 0.25),
                control2: p(0.25, -0.22)
            )
            path.addCurve(
                to: p(0.5, 1),
                control1: p(0.75, -0.22),
                control2: p(1.49, 0.25)
            )
            path.closeSubpath()
        case .arrow:
            let length = max(0.001, hypot(dx, dy))
            let r = min(length * 0.2, width * 1.6)
            func arrowPoint(_ t: CGFloat, _ offset: CGFloat) -> CGPoint {
                CGPoint(
                    x: a.x + dx * t - dy / length * offset,
                    y: a.y + dy * t + dx / length * offset
                )
            }
            path.addLines(between: [
                arrowPoint(0, -r / 2), arrowPoint(0.65, -r / 2),
                arrowPoint(0.65, -r),
                b, arrowPoint(0.65, r), arrowPoint(0.65, r / 2),
                arrowPoint(0, r / 2),
            ])
            path.closeSubpath()
        default:
            let count =
                switch kind {
                case .triangle: 3
                case .diamond: 4
                case .pentagon: 5
                case .hexagon: 6
                case .octagon: 8
                default: 10
                }
            for i in 0..<count {
                let angle = CGFloat(i) * 2 * .pi / CGFloat(count)
                let r: CGFloat =
                    kind == .star && !i.isMultiple(of: 2) ? 0.22 : 0.5
                let vertex = p(0.5 + r * sin(angle), 0.5 - r * cos(angle))
                if i == 0 {
                    path.move(to: vertex)
                } else {
                    path.addLine(to: vertex)
                }
            }
            path.closeSubpath()
        }
        return [Part(path: path, width: solid ? 0 : width, color: color)]
            + extra
    }
}
