import UIKit

nonisolated enum DrawingRenderer {
    static func image(
        strokes: [Stroke],
        side: CanvasSide,
        layerSides: LayerSides = [:],
        canvasWidth: Int,
        canvasHeight: Int,
        whiteBackground: Bool,
        visibleLayers: Set<LayerKind>,
        referenceImage: UIImage? = nil,
        referenceOpacity: Double = 0.45,
        referenceOverDrawing: Bool = false,
        referenceTransform: ReferenceTransform = ReferenceTransform(),
        iconBackground: UIColor? = nil
    ) -> UIImage {
        let size = CGSize(width: canvasWidth, height: canvasHeight)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = whiteBackground || iconBackground != nil
        let outputSize =
            iconBackground == nil ? size : CGSize(width: 1024, height: 1024)
        if iconBackground != nil { format.preferredRange = .standard }
        let renderer = UIGraphicsImageRenderer(size: outputSize, format: format)
        return renderer.image { rendererContext in
            let cg = rendererContext.cgContext
            if let iconBackground {
                // Flatten the entire square, including any padding around a non-square canvas.
                cg.setFillColor(iconBackground.withAlphaComponent(1).cgColor)
                cg.fill(CGRect(origin: .zero, size: outputSize))
                let scale = outputSize.width / max(size.width, size.height)
                cg.translateBy(
                    x: (outputSize.width - size.width * scale) / 2,
                    y: (outputSize.height - size.height * scale) / 2
                )
                cg.scaleBy(x: scale, y: scale)
                cg.clip(to: CGRect(origin: .zero, size: size))
            } else if whiteBackground {
                cg.setFillColor(UIColor.white.cgColor)
                cg.fill(CGRect(origin: .zero, size: size))
            }
            if let referenceImage, !referenceOverDrawing {
                drawReference(
                    referenceImage,
                    in: cg,
                    size: size,
                    opacity: referenceOpacity,
                    transform: referenceTransform
                )
            }
            for kind in LayerKind.allCases where visibleLayers.contains(kind) {
                for stroke in strokes
                where stroke.appears(on: side, using: layerSides)
                    && stroke.layer == kind
                {
                    draw(stroke, in: cg, size: size)
                }
            }
            if let referenceImage, referenceOverDrawing {
                drawReference(
                    referenceImage,
                    in: cg,
                    size: size,
                    opacity: referenceOpacity,
                    transform: referenceTransform
                )
            }
        }
    }

    private static func drawReference(
        _ image: UIImage,
        in cg: CGContext,
        size: CGSize,
        opacity: Double,
        transform: ReferenceTransform
    ) {
        let fillScale = max(
            size.width / image.size.width,
            size.height / image.size.height
        )
        let w = image.size.width * fillScale
        let h = image.size.height * fillScale
        cg.saveGState()
        cg.setAlpha(CGFloat(opacity))
        cg.translateBy(
            x: size.width / 2 + CGFloat(transform.offsetX) * size.width,
            y: size.height / 2 + CGFloat(transform.offsetY) * size.height
        )
        cg.rotate(by: CGFloat(transform.rotation) * .pi / 180)
        cg.scaleBy(x: CGFloat(transform.scale), y: CGFloat(transform.scale))
        image.draw(in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        cg.restoreGState()
    }

    static func draw(_ stroke: Stroke, in cg: CGContext, size: CGSize) {
        cg.saveGState()
        defer { cg.restoreGState() }

        switch stroke.brush {
        case .celShade: cg.setBlendMode(.multiply)
        case .rimLight: cg.setBlendMode(.screen)
        default: cg.setBlendMode(stroke.layer.cgBlendMode)
        }

        if stroke.brush.isGameTool {
            GameToolRenderer.draw(stroke, in: cg, size: size)
            return
        }
        if let data = stroke.fillPNG, let image = UIImage(data: data) {
            if let shift = stroke.rasterOffset {
                cg.translateBy(
                    x: shift.width * size.width,
                    y: shift.height * size.height
                )
            }
            if stroke.flipped == true {
                cg.translateBy(x: size.width, y: 0)
                cg.scaleBy(x: -1, y: 1)
            }
            cg.interpolationQuality = stroke.pixelArt == true ? .none : .high
            image.draw(
                in: CGRect(origin: .zero, size: size),
                blendMode: stroke.brush == .celShade
                    ? .multiply
                    : stroke.brush == .rimLight
                        ? .screen : stroke.layer.cgBlendMode,
                alpha: stroke.opacity
            )
            return
        }
        let pts = stroke.points.map {
            CGPoint(x: $0.x * size.width, y: $0.y * size.height)
        }
        guard let first = pts.first else { return }
        let lineWidth = max(1, stroke.width * size.width)
        var alpha = stroke.opacity
        if stroke.brush == .marker { alpha *= 0.55 }
        if stroke.brush == .airbrush { alpha *= 0.5 }
        let color = stroke.color.uiColor.withAlphaComponent(alpha)

        if stroke.filled {
            let path = fillPath(pts, polygon: stroke.polygon == true)
            path.usesEvenOddFillRule = stroke.evenOdd == true
            color.setFill()
            path.fill()
            return
        }
        if pts.count == 1 {
            color.setFill()
            UIBezierPath(
                ovalIn: CGRect(
                    x: first.x - lineWidth / 2,
                    y: first.y - lineWidth / 2,
                    width: lineWidth,
                    height: lineWidth
                )
            ).fill()
            return
        }
        if stroke.brush == .airbrush {
            cg.setShadow(
                offset: .zero,
                blur: lineWidth * CGFloat(1 - stroke.hardness) * 1.5 + 2,
                color: color.cgColor
            )
        }
        color.setStroke()
        if let factors = stroke.widthFactors, factors.count == pts.count,
            factors.contains(where: { abs($0 - 1) > 0.01 })
        {
            for i in 1..<pts.count {
                var factor = (factors[i - 1] + factors[i]) / 2
                if stroke.brush == .ink {
                    let t = Double(i) / Double(max(pts.count - 1, 1))
                    factor *= 0.30 + 0.70 * sin(.pi * min(max(t, 0.02), 0.98))
                }
                let segment = UIBezierPath()
                segment.move(to: pts[i - 1])
                segment.addLine(to: pts[i])
                segment.lineWidth = max(0.5, lineWidth * factor)
                segment.lineCapStyle = .round
                segment.stroke()
            }
            return
        }
        if stroke.brush == .ink {
            for i in 1..<pts.count {
                let t = Double(i) / Double(max(pts.count - 1, 1))
                let taper = 0.30 + 0.70 * sin(.pi * min(max(t, 0.02), 0.98))
                let segment = UIBezierPath()
                segment.move(to: pts[i - 1])
                segment.addLine(to: pts[i])
                segment.lineWidth = lineWidth * taper
                segment.lineCapStyle = .round
                segment.stroke()
            }
            return
        }
        let path = smoothedPath(pts)
        path.lineWidth = lineWidth
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        if stroke.brush == .pencil {
            path.setLineDash(
                [lineWidth * 0.7, lineWidth * 0.45],
                count: 2,
                phase: 0
            )
        }
        path.stroke()
    }

    static func fillPath(_ points: [CGPoint], polygon: Bool) -> UIBezierPath {
        let path = polygon ? UIBezierPath() : smoothedPath(points)
        if polygon, let first = points.first {
            path.move(to: first)
            for point in points.dropFirst() { path.addLine(to: point) }
        }
        path.close()
        return path
    }

    static func smoothedPath(_ pts: [CGPoint]) -> UIBezierPath {
        let path = UIBezierPath()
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
            path.addQuadCurve(to: mid, controlPoint: pts[i])
        }
        path.addLine(to: pts[pts.count - 1])
        return path
    }
}
