//
//  FillEngine.swift
//  Mirror Shade
//
//  Created by Tufan Cakir on 24.12.26.
//

import UIKit

nonisolated

    extension RGBA
{
    fileprivate func mixed(with other: RGBA, at t: Double) -> RGBA {
        let u = 1 - t
        let alpha = a * u + other.a * t
        guard alpha > 0 else { return RGBA(r: 0, g: 0, b: 0, a: 0) }
        let k = other.a * t / alpha
        return RGBA(
            r: r + (other.r - r) * k,
            g: g + (other.g - g) * k,
            b: b + (other.b - b) * k,
            a: alpha
        )
    }
}

nonisolated struct FillEngine {
    let width: Int
    let height: Int
    let side: CanvasSide
    let layer: LayerKind
    let visible: Set<LayerKind>
    let settings: FillSettings
    let color: RGBA
    let points: [CGPoint]
    let mirror: Bool
    let texture: Data?

    private var mode: FillMode { settings.mode }
    private var mirrored: Bool {
        mode == .mirror || (mirror && mode != .replace)
    }
    private var flatten: Bool {
        mode == .erase || settings.alphaLock || mode == .replace
    }
    private var bounds: CGRect {
        CGRect(x: 0, y: 0, width: width, height: height)
    }

    private func bitmap(_ data: UnsafeMutableRawPointer?, _ w: Int, _ h: Int)
        throws -> CGContext
    {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: data,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { throw FillMask.MaskError.allocation }
        return context
    }

    private func raster(_ strokes: [Stroke], layers: Set<LayerKind>) throws
        -> [UInt8]
    {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard
            strokes.contains(where: {
                $0.side == side && layers.contains($0.layer)
            })
        else { return bytes }
        try bytes.withUnsafeMutableBytes { raw in
            let context = try bitmap(raw.baseAddress, width, height)
            // Render directly into the sampling buffer, sharing the exporter's stroke renderer.
            context.translateBy(x: 0, y: bounds.height)
            context.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(context)
            defer { UIGraphicsPopContext() }
            for kind in LayerKind.allCases where layers.contains(kind) {
                for stroke in strokes
                where stroke.side == side && stroke.layer == kind {
                    try Task.checkCancellation()
                    DrawingRenderer.draw(stroke, in: context, size: bounds.size)
                }
            }
        }
        return bytes
    }

    // Inspect exactly the drawable layers, excluding the checkerboard, ghosts and reference.
    @concurrent
    func bottomPadding(_ strokes: [Stroke]) async throws -> Int? {
        let pixels = try raster(strokes, layers: visible)
        for y in (0..<height).reversed() {
            try Task.checkCancellation()
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] != 0 {
                return height - y - 1
            }
        }
        return nil
    }

    private func pathMask() throws -> FillMask {
        var mask = FillMask(width, height)
        try mask.pixels.withUnsafeMutableBytes { raw in
            guard
                let cg = CGContext(
                    data: raw.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width,
                    space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: 0
                )
            else { throw FillMask.MaskError.allocation }
            let path = DrawingRenderer.fillPath(
                points.map {
                    CGPoint(x: $0.x * bounds.width, y: $0.y * bounds.height)
                },
                polygon: mode == .polygon
            )
            // Match UIKit's top-left touch coordinates to the bitmap's scanline order.
            cg.translateBy(x: 0, y: bounds.height)
            cg.scaleBy(x: 1, y: -1)
            cg.setShouldAntialias(settings.smooth && !settings.crisp)
            cg.setFillColor(gray: 1, alpha: 1)
            cg.addPath(path.cgPath)
            cg.fillPath(using: settings.evenOdd ? .evenOdd : .winding)
        }
        return mask
    }

    private func index(_ point: CGPoint) -> Int {
        min(height - 1, max(0, Int(point.y * bounds.height))) * width
            + min(width - 1, max(0, Int(point.x * bounds.width)))
    }

    func sample(_ strokes: [Stroke]) throws -> [UInt8] {
        let bytes = try raster(strokes, layers: [layer])
        let i = index(points.first ?? .zero) * 4
        return Array(bytes[i..<(i + 4)])
    }

    private func region(_ bytes: [UInt8], target: [UInt8]?) throws -> FillMask {
        var mask = FillMask(width, height)
        let seed = index(points.first ?? .zero)
        let base = target ?? Array(bytes[(seed * 4)..<(seed * 4 + 4)])
        let tolerance = Int((settings.tolerance * 255).rounded())
        try mask.select(
            bytes,
            matching: base,
            tolerance: tolerance,
            silhouette: mode.lighting
        )
        if mode.samples && settings.contiguous {
            try mask.connected(to: seed, gap: Int(settings.gap))
        }
        if mode == .bucket && base[3] == 0 && !settings.crisp && settings.smooth
            && settings.edgeExpansion == 0 && settings.edgeFeather == 0 && !settings.alphaLock {
            try mask.coverInkEdge(bytes, red: color.r, green: color.g, blue: color.b)
        }
        return mask
    }

    // A solid overlay needs no pixel-by-pixel color calculation.
    private func solidPNG(mask: inout FillMask, fullCanvas: Bool) throws -> Data
    {
        let context = try bitmap(nil, width, height)
        if !fullCanvas {
            try mask.pixels.withUnsafeMutableBytes { raw in
                guard
                    let gray = CGContext(
                        data: raw.baseAddress,
                        width: width,
                        height: height,
                        bitsPerComponent: 8,
                        bytesPerRow: width,
                        space: CGColorSpaceCreateDeviceGray(),
                        bitmapInfo: 0
                    ),
                    let image = gray.makeImage()
                else { throw FillMask.MaskError.allocation }
                context.clip(to: bounds, mask: image)
            }
        }
        try Task.checkCancellation()
        context.setFillColor(
            red: color.r,
            green: color.g,
            blue: color.b,
            alpha: color.a * settings.opacity
        )
        context.fill(bounds)
        guard let image = context.makeImage(),
            let data = UIImage(cgImage: image).pngData()
        else { throw FillMask.MaskError.allocation }
        return data
    }

    func apply(to strokes: [Stroke], target: [UInt8]? = nil) throws -> [Stroke]
    {
        try Task.checkCancellation()
        var stroke = Stroke(
            side: side,
            layer: layer,
            brush: .fill,
            color: color,
            width: 0,
            opacity: settings.opacity,
            hardness: 1,
            points: points,
            filled: true
        )
        if settings.opacity == 0 { return strokes }
        if settings.vector && !mirrored {
            stroke.evenOdd = settings.evenOdd
            stroke.polygon = mode == .polygon
            return strokes + [stroke]
        }
        var output = flatten ? try raster(strokes, layers: [layer]) : []
        var mask: FillMask
        var fullCanvas = false
        if mode.path {
            mask = try pathMask()
        } else {
            let layers =
                settings.visible && mode != .replace ? visible : [layer]
            if !flatten && mode.samples
                && !strokes.contains(where: {
                    $0.side == side && layers.contains($0.layer)
                })
            {
                fullCanvas =
                    settings.edgeExpansion >= 0
                    && (settings.edgeFeather == 0 || settings.crisp)
                mask = FillMask(width, height, value: 255)
            } else {
                let input =
                    flatten && layers == [layer]
                    ? output : try raster(strokes, layers: layers)
                mask = try region(input, target: target)
            }
        }
        if !fullCanvas && !mode.lighting && mode != .replace {
            try mask.adjust(
                by: Int(settings.edgeExpansion),
                feather: settings.crisp ? 0 : settings.edgeFeather
            )
            if mode.samples && mode != .bucket && settings.smooth && !settings.crisp {
                try mask.smoothBoundary()
            }
        }
        guard mask.pixels.contains(where: { $0 > 0 }) else { return strokes }
        if !flatten && (mode == .bucket || mode.path) {
            if mirrored && !fullCanvas {
                try mask.mirror(vertical: settings.vertical)
            }
            stroke.fillPNG = try solidPNG(mask: &mask, fullCanvas: fullCanvas)
            stroke.points = []
            stroke.opacity = 1
            stroke.pixelArt = settings.crisp
            return strokes + [stroke]
        }
        let distance =
            mode.lighting || mode == .contour
            ? try mask.distances(inside: true) : []
        if !flatten { output = Array(repeating: 0, count: width * height * 4) }
        let tile = try patternTile()
        let origin = points.first ?? .zero
        let end = points.last ?? origin
        var dx = (end.x - origin.x) * bounds.width
        var dy = (end.y - origin.y) * bounds.height
        if hypot(dx, dy) < 1 {
            dx = bounds.width / 2
            dy = 0
        }
        let length = hypot(dx, dy)
        let radians = settings.angle * .pi / 180
        let c = cos(radians)
        let s = sin(radians)
        let shadow = color.celShadow
        let light = color.celLight
        let reflectOverlap =
            mirrored
            && [.gradient, .pattern, .dither, .cel, .rim].contains(mode)
        let originIndex = index(origin)
        let preferLowerIndex =
            originIndex
            <= mask.reflected(originIndex, vertical: settings.vertical)
        var changed = false
        for y in 0..<height {
            try Task.checkCancellation()
            for x in 0..<width {
                let i = y * width + x
                let other =
                    mirrored
                    ? mask.reflected(i, vertical: settings.vertical) : i
                // Union before compositing. Each destination is written at most once.
                let tie = reflectOverlap && mask.pixels[other] == mask.pixels[i]
                let useOther =
                    mask.pixels[other] > mask.pixels[i]
                    || (tie && (preferLowerIndex ? other < i : other > i))
                let source = useOther ? other : i
                guard mask.pixels[source] > 0 else { continue }
                let j = i * 4
                let alpha = Double(output[j + 3]) / 255
                if (settings.alphaLock || mode == .erase) && alpha == 0 {
                    continue
                }
                let px = Double(source % width) + 0.5
                let py = Double(source / width) + 0.5
                var paint = color
                var strength =
                    settings.opacity * Double(mask.pixels[source]) / 255
                switch mode {
                case .gradient:
                    let u = px - origin.x * bounds.width
                    let v = py - origin.y * bounds.height
                    let t: Double
                    switch settings.gradient {
                    case 1: t = min(1, hypot(u, v) / length)
                    case 2:
                        let turn = (atan2(v, u) - atan2(dy, dx)) / (2 * .pi)
                        t = turn - floor(turn)
                    default:
                        t = min(
                            1,
                            max(0, (u * dx + v * dy) / (length * length))
                        )
                    }
                    paint.a = settings.startAlpha
                    if settings.threeStops {
                        let m = settings.midpoint
                        paint =
                            t < m
                            ? paint.mixed(with: settings.middle, at: t / m)
                            : settings.middle.mixed(
                                with: settings.second,
                                at: (t - m) / (1 - m)
                            )
                    } else {
                        paint = paint.mixed(with: settings.second, at: t)
                    }
                case .pattern:
                    paint = pattern(
                        px * c + py * s,
                        py * c - px * s,
                        tile: tile
                    )
                case .dither:
                    if FillMask.bayer(
                        source % width,
                        source / width,
                        size: settings.matrix
                    ) >= settings.mix {
                        paint = settings.second
                    }
                case .contour:
                    let d = Double(distance[source] - 3) / (3 * settings.width)
                    if d >= 1 { continue }
                    paint = color.mixed(
                        with: settings.second,
                        at: floor(d * settings.levels) / (settings.levels - 1)
                    )
                case .cel, .rim:
                    // A shifted silhouette approximates directional bands without a depth model.
                    let sign = mode == .rim ? 1.0 : -1.0
                    let tx = Int(floor(px + sign * c * settings.width))
                    let ty = Int(floor(py + sign * s * settings.width))
                    let d = Double(distance[source] - 3) / (3 * settings.width)
                    guard d < 1 else { continue }
                    if tx >= 0 && tx < width && ty >= 0 && ty < height
                        && mask.pixels[ty * width + tx] > 0
                    {
                        continue
                    }
                    paint = mode == .rim ? light : shadow
                    if mode == .cel {
                        strength *=
                            1 - floor(d * settings.levels) / settings.levels
                    }
                default: break
                }
                if mode.lighting && mask.pixels[i] == 0 { continue }
                if mode.lighting && settings.alphaLock {
                    let r = Double(output[j]) / (255 * alpha)
                    let g = Double(output[j + 1]) / (255 * alpha)
                    let b = Double(output[j + 2]) / (255 * alpha)
                    func blend(_ base: Double, _ light: Double) -> Double {
                        mode == .cel
                            ? base * light : 1 - (1 - base) * (1 - light)
                    }
                    paint = RGBA(
                        r: blend(r, paint.r),
                        g: blend(g, paint.g),
                        b: blend(b, paint.b)
                    )
                }
                strength *= paint.a
                if strength == 0 { continue }
                let old =
                    mode == .erase || mode == .replace || settings.alphaLock
                    ? 1 - strength : 0
                let gain =
                    mode == .erase
                    ? 0 : strength * (settings.alphaLock ? alpha : 1)
                func byte(_ value: Double) -> UInt8 {
                    UInt8(max(0, min(255, value.rounded())))
                }
                output[j] = byte(Double(output[j]) * old + paint.r * gain * 255)
                output[j + 1] = byte(
                    Double(output[j + 1]) * old + paint.g * gain * 255
                )
                output[j + 2] = byte(
                    Double(output[j + 2]) * old + paint.b * gain * 255
                )
                output[j + 3] = byte((alpha * old + gain) * 255)
                changed = true
            }
        }
        guard changed else { return strokes }
        try Task.checkCancellation()
        stroke.fillPNG = try output.withUnsafeMutableBytes { raw in
            let cg = try bitmap(raw.baseAddress, width, height)
            guard let image = cg.makeImage(),
                let data = UIImage(cgImage: image).pngData()
            else { throw FillMask.MaskError.allocation }
            return data
        }
        stroke.points = []
        stroke.opacity = 1
        stroke.pixelArt = settings.crisp
        if !flatten && mode.lighting {
            stroke.brush = mode == .cel ? .celShade : .rimLight
        }
        let retained =
            flatten
            ? strokes.filter { $0.side != side || $0.layer != layer } : strokes
        return retained + [stroke]
    }

    private func patternTile() throws -> [UInt8] {
        guard mode == .pattern && settings.pattern == 5 else { return [] }
        guard let texture, let image = UIImage(data: texture)?.cgImage else {
            throw FillMask.MaskError.allocation
        }
        let n = Int(settings.scale)
        var tile = [UInt8](repeating: 0, count: n * n * 4)
        try tile.withUnsafeMutableBytes { raw in
            let cg = try bitmap(raw.baseAddress, n, n)
            cg.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
        }
        return tile
    }

    private func pattern(_ x: Double, _ y: Double, tile: [UInt8]) -> RGBA {
        let size = settings.scale
        let period = size + settings.spacing
        func wrap(_ v: Double) -> Double { v - floor(v / period) * period }
        let u = wrap(x)
        let v = wrap(y)
        let on: Bool
        switch settings.pattern {
        case 1: on = hypot(u - size / 2, v - size / 2) <= size / 2
        case 2:
            on =
                u < size && v < size
                && (Int(floor(x / period)) + Int(floor(y / period))).isMultiple(
                    of: 2
                )
        case 3: on = wrap((x + y) / sqrt(2)) < size
        case 4: on = u < size || v < size
        case 5:
            guard u < size, v < size else { return settings.second }
            let j = (Int(v) * Int(size) + Int(u)) * 4
            let a = Double(tile[j + 3])
            let divisor = max(1, a)
            return RGBA(
                r: Double(tile[j]) / divisor,
                g: Double(tile[j + 1]) / divisor,
                b: Double(tile[j + 2]) / divisor,
                a: a / 255
            )
        default: on = u < size
        }
        return on ? color : settings.second
    }
}

extension FillEngine {
    @concurrent
    func run(frames: [AnimationFrame], current: Int, indices: [Int])
        async throws -> [Int: [Stroke]]
    {
        let target =
            mode == .replace ? try sample(frames[current].strokes) : nil
        var results: [Int: [Stroke]] = [:]
        for index in indices {
            try Task.checkCancellation()
            try autoreleasepool {
                let original = frames[index].strokes
                let result = try apply(to: original, target: target)
                if result != original { results[index] = result }
            }
        }
        return results
    }
}
