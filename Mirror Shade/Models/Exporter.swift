//
//  Exporter.swift
//  Mirror Shade
//
//  Created by Tufan Cakir on 11.11.26.
//

import ImageIO
import UIKit
import UniformTypeIdentifiers

// MARK: - Export-Formate

enum ExportFormat: String, CaseIterable, Identifiable {
    case png = "PNG"
    case jpg = "JPG"
    case heic = "HEIC"
    case webp = "WebP"
    var id: String { rawValue }

    var utType: UTType {
        switch self {
        case .png: return .png
        case .jpg: return .jpeg
        case .heic: return .heic
        case .webp: return .webP
        }
    }
    var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpg: return "jpg"
        case .heic: return "heic"
        case .webp: return "webp"
        }
    }
    /// JPG/HEIC kennen keine Transparenz
    var supportsTransparency: Bool { self == .png || self == .webp }
}

// MARK: - Zeichnung als Bild rendern (native Canvas-Größe)

nonisolated enum DrawingRenderer {
    static func image(
        strokes: [Stroke],
        side: CanvasSide,
        canvasWidth: Int,
        canvasHeight: Int,
        whiteBackground: Bool,
        visibleLayers: Set<LayerKind>,
        referenceImage: UIImage? = nil,
        referenceOpacity: Double = 0.45,
        referenceOverDrawing: Bool = false,
        referenceTransform: ReferenceTransform = ReferenceTransform()
    ) -> UIImage {
        let size = CGSize(width: canvasWidth, height: canvasHeight)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = whiteBackground
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { rendererContext in
            let cg = rendererContext.cgContext
            if whiteBackground {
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
                where stroke.side == side && stroke.layer == kind {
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
        // Aspect-Fill als Ausgangsgröße, dann Nutzer-Transform (Position/Scale/Rotation)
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

        if let data = stroke.fillPNG, let image = UIImage(data: data) {
            if let shift = stroke.rasterOffset {
                cg.translateBy(x: shift.width * size.width, y: shift.height * size.height)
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
            // Apple-Pencil-Druck/Neigung: jedes Segment mit eigener Breite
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
            // Auslaufende Spitzen (Anime-Lineart)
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

    /// Geschwungene Linie: quadratische Bézier-Kurven durch die Mittelpunkte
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

// MARK: - Dateien schreiben: Bild, GIF, Sprite-Sheet, HTML, Atlas-JSON

enum ImageExporter {
    private static func tempURL(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(name)
    }

    /// PNG / JPG / HEIC / WebP über ImageIO
    static func write(image: UIImage, format: ExportFormat, name: String)
        -> URL?
    {
        guard let cgImage = image.cgImage else { return nil }
        let url = tempURL("\(name).\(format.fileExtension)")
        guard
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL,
                format.utType.identifier as CFString,
                1,
                nil
            )
        else { return nil }
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.9
        ]
        CGImageDestinationAddImage(
            destination,
            cgImage,
            properties as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else { return nil }
        return url
    }

    /// Animiertes GIF (loop = endlos wiederholen, sonst einmal abspielen)
    static func writeGIF(
        images: [UIImage],
        fps: Double,
        name: String,
        loop: Bool = true
    ) -> URL? {
        guard !images.isEmpty else { return nil }
        let url = tempURL("\(name).gif")
        guard
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL,
                UTType.gif.identifier as CFString,
                images.count,
                nil
            )
        else { return nil }
        if loop {
            let gifProperties: [CFString: Any] = [
                kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
            ]
            CGImageDestinationSetProperties(
                destination,
                gifProperties as CFDictionary
            )
        }
        let frameProperties: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: 1.0 / max(fps, 1)
            ]
        ]
        for image in images {
            guard let cgImage = image.cgImage else { continue }
            CGImageDestinationAddImage(
                destination,
                cgImage,
                frameProperties as CFDictionary
            )
        }
        guard CGImageDestinationFinalize(destination) else { return nil }
        return url
    }

    /// Sprite-Sheet als Raster (für Game-Engines)
    static func spriteSheet(images: [UIImage], columns: Int) -> UIImage? {
        guard let first = images.first else { return nil }
        let frameSize = first.size
        let cols = max(1, columns)
        let rows = Int(ceil(Double(images.count) / Double(cols)))
        let size = CGSize(
            width: frameSize.width * CGFloat(cols),
            height: frameSize.height * CGFloat(rows)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            for (index, image) in images.enumerated() {
                let x = CGFloat(index % cols) * frameSize.width
                let y = CGFloat(index / cols) * frameSize.height
                image.draw(
                    in: CGRect(
                        x: x,
                        y: y,
                        width: frameSize.width,
                        height: frameSize.height
                    )
                )
            }
        }
    }

    /// Ein Animation-Tag im Atlas (Frame-Indizes beziehen sich aufs Sprite-Sheet)
    struct AtlasTag: Codable {
        var name: String
        var from: Int
        var to: Int
        var frameIndices: [Int]
        var fps: Double
        var loop: Bool
        var pingPong: Bool
        var color: String
    }

    /// Atlas-JSON zum Sprite-Sheet (Frame-Rechtecke + FPS + Animation-Tags)
    static func writeAtlasJSON(
        frameCount: Int,
        columns: Int,
        frameWidth: Int,
        frameHeight: Int,
        fps: Double,
        imageName: String,
        name: String,
        tags: [AtlasTag] = []
    ) -> URL? {
        struct AtlasFrame: Codable {
            var index: Int, x: Int, y: Int, width: Int, height: Int,
                duration: Double
        }
        struct Atlas: Codable {
            var image: String, frameWidth: Int, frameHeight: Int
            var fps: Double, frames: [AtlasFrame], tags: [AtlasTag]
        }
        let cols = max(1, columns)
        let frames = (0..<frameCount).map { i in
            AtlasFrame(
                index: i,
                x: (i % cols) * frameWidth,
                y: (i / cols) * frameHeight,
                width: frameWidth,
                height: frameHeight,
                duration: 1.0 / max(fps, 1)
            )
        }
        let atlas = Atlas(
            image: imageName,
            frameWidth: frameWidth,
            frameHeight: frameHeight,
            fps: fps,
            frames: frames,
            tags: tags
        )
        guard let data = try? JSONEncoder().encode(atlas) else { return nil }
        let url = tempURL("\(name).json")
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    /// Eigenständige HTML-Webseite mit eingebetteter Sprite-Animation (CSS steps)
    static func writeHTMLAnimation(
        stripImage: UIImage,
        frameCount: Int,
        fps: Double,
        frameWidth: Int,
        frameHeight: Int,
        title: String,
        name: String,
        loop: Bool = true,
        pingPong: Bool = false
    ) -> URL? {
        guard let pngData = stripImage.pngData() else { return nil }
        let base64 = pngData.base64EncodedString()
        let duration = Double(frameCount) / max(fps, 1)
        let iteration = loop ? "infinite" : "1 forwards"
        let direction = pingPong ? " alternate" : ""
        let html = """
            <!DOCTYPE html>
            <html lang="de">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <title>\(title) – Mirror Shade</title>
            <style>
              body { margin:0; min-height:100vh; display:grid; place-items:center;
                     background:#111118; font-family:system-ui,sans-serif; color:#eee; }
              .stage { width:min(90vw, \(frameWidth)px); aspect-ratio:\(frameWidth)/\(frameHeight);
                       overflow:hidden; }
              .strip { width:calc(\(frameCount) * 100%); height:100%; display:block;
                       image-rendering:auto;
                       animation:play \(String(format: "%.3f", duration))s steps(\(frameCount)) \(iteration)\(direction); }
              @keyframes play { to { transform:translateX(-100%); } }
              p { text-align:center; opacity:.6; font-size:14px; }
            </style>
            </head>
            <body>
              <div>
                <div class="stage"><img class="strip" src="data:image/png;base64,\(base64)" alt="\(title)"></div>
                <p>\(title) · \(frameCount) Frames · \(Int(fps)) FPS · \(frameWidth)×\(frameHeight) px</p>
              </div>
            </body>
            </html>
            """
        let url = tempURL("\(name).html")
        do {
            try html.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
