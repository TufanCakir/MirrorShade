import SwiftUI

enum CanvasRenderer {
    private static let rasterCache: NSCache<NSUUID, UIImage> = {
        let cache = NSCache<NSUUID, UIImage>()
        cache.totalCostLimit = 96 * 1024 * 1024
        return cache
    }()

    static func render(
        _ stroke: Stroke,
        in context: GraphicsContext,
        size: CGSize,
        extraOpacity: Double = 1
    ) {
        var ctx = context
        switch stroke.brush {
        case .celShade: ctx.blendMode = .multiply
        case .rimLight: ctx.blendMode = .screen
        default: ctx.blendMode = stroke.layer.blendMode
        }
        if stroke.brush.isGameTool {
            ctx.opacity = extraOpacity
            ctx.withCGContext {
                GameToolRenderer.draw(stroke, in: $0, size: size)
            }
            return
        }
        if let data = stroke.fillPNG {
            let key = stroke.id as NSUUID
            guard
                let image = Self.rasterCache.object(forKey: key)
                    ?? UIImage(data: data)
            else { return }
            if Self.rasterCache.object(forKey: key) == nil {
                Self.rasterCache.setObject(
                    image,
                    forKey: key,
                    cost: Int(image.size.width * image.size.height * 4)
                )
            }
            if let shift = stroke.rasterOffset {
                ctx.translateBy(
                    x: shift.width * size.width,
                    y: shift.height * size.height
                )
            }
            if stroke.flipped == true {
                ctx.translateBy(x: size.width, y: 0)
                ctx.scaleBy(x: -1, y: 1)
            }
            ctx.opacity = stroke.opacity * extraOpacity
            ctx.draw(
                Image(uiImage: image).interpolation(
                    stroke.pixelArt == true ? .none : .high
                ),
                in: CGRect(origin: .zero, size: size)
            )
            return
        }
        if stroke.brush == .airbrush {
            ctx.addFilter(.blur(radius: max(1, (1 - stroke.hardness) * 14)))
        }

        let pts = stroke.points.map {
            CGPoint(x: $0.x * size.width, y: $0.y * size.height)
        }
        guard let first = pts.first else { return }
        let lineWidth = max(1, stroke.width * size.width)
        var alpha = stroke.opacity * extraOpacity
        if stroke.brush == .marker { alpha *= 0.55 }
        if stroke.brush == .airbrush { alpha *= 0.5 }
        let paint = GraphicsContext.Shading.color(
            stroke.color.color.opacity(alpha)
        )

        if stroke.filled {
            let path = DrawingRenderer.fillPath(
                pts,
                polygon: stroke.polygon == true
            )
            ctx.fill(
                Path(path.cgPath),
                with: paint,
                style: FillStyle(eoFill: stroke.evenOdd == true)
            )
            return
        }
        if pts.count == 1 {
            let r = lineWidth / 2
            ctx.fill(
                Path(
                    ellipseIn: CGRect(
                        x: first.x - r,
                        y: first.y - r,
                        width: lineWidth,
                        height: lineWidth
                    )
                ),
                with: paint
            )
            return
        }
        if stroke.brush == .rimLight {
            ctx.stroke(
                smoothedPath(pts),
                with: .color(stroke.color.color.opacity(alpha * 0.35)),
                style: StrokeStyle(
                    lineWidth: lineWidth * 2.6,
                    lineCap: .round,
                    lineJoin: .round
                )
            )
        }
        if let factors = stroke.widthFactors, factors.count == pts.count,
            factors.contains(where: { abs($0 - 1) > 0.01 })
        {
            for i in 1..<pts.count {
                var factor = (factors[i - 1] + factors[i]) / 2
                if stroke.brush == .ink {
                    let t = Double(i) / Double(max(pts.count - 1, 1))
                    factor *= 0.30 + 0.70 * sin(.pi * min(max(t, 0.02), 0.98))
                }
                var segment = Path()
                segment.move(to: pts[i - 1])
                segment.addLine(to: pts[i])
                ctx.stroke(
                    segment,
                    with: paint,
                    style: StrokeStyle(
                        lineWidth: max(0.5, lineWidth * factor),
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            }
            return
        }
        if stroke.brush == .ink {
            for i in 1..<pts.count {
                let t = Double(i) / Double(max(pts.count - 1, 1))
                let taper = 0.30 + 0.70 * sin(.pi * min(max(t, 0.02), 0.98))
                var segment = Path()
                segment.move(to: pts[i - 1])
                segment.addLine(to: pts[i])
                ctx.stroke(
                    segment,
                    with: paint,
                    style: StrokeStyle(
                        lineWidth: lineWidth * taper,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            }
            return
        }
        let dash: [CGFloat] =
            stroke.brush == .pencil
            ? [lineWidth * 0.7, lineWidth * 0.45] : []
        ctx.stroke(
            smoothedPath(pts),
            with: paint,
            style: StrokeStyle(
                lineWidth: lineWidth,
                lineCap: .round,
                lineJoin: .round,
                dash: dash
            )
        )
    }

    private static func smoothedPath(_ pts: [CGPoint]) -> Path {
        var path = Path()
        guard let first = pts.first else { return path }
        path.move(to: first)
        guard pts.count > 2 else {
            if pts.count == 2 { path.addLine(to: pts[1]) }
            return path
        }
        for i in 1..<(pts.count - 1) {
            let mid = CGPoint(
                x: (pts[i].x + pts[i + 1].x) / 2,
                y: (pts[i].y + pts[i + 1].y) / 2
            )
            path.addQuadCurve(to: mid, control: pts[i])
        }
        path.addLine(to: pts[pts.count - 1])
        return path
    }
}
