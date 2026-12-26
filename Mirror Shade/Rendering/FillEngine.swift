import UIKit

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

    var mode: FillMode { settings.mode }
    var mirrored: Bool {
        mode == .mirror || (mirror && mode != .replace)
    }
    var flatten: Bool {
        mode == .erase || settings.alphaLock || mode == .replace
    }
    var bounds: CGRect {
        CGRect(x: 0, y: 0, width: width, height: height)
    }

    func bitmap(_ data: UnsafeMutableRawPointer?, _ w: Int, _ h: Int)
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

    func index(_ point: CGPoint) -> Int {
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
        let automaticEdges =
            mode == .bucket && settings.smooth && !settings.crisp
            && !settings.alphaLock && settings.edgeExpansion == 0
            && settings.edgeFeather == 0
        // Allow insignificant rounding differences from rasterization and PNG conversion.
        let tolerance = max(
            automaticEdges && base[3] == 255 ? 2 : 0,
            Int((settings.tolerance * 255).rounded())
        )
        try mask.select(
            bytes,
            matching: base,
            tolerance: tolerance,
            silhouette: mode.lighting
        )
        if mode.samples && settings.contiguous {
            try mask.connected(to: seed, gap: Int(settings.gap))
            if automaticEdges && base[3] == 255 && settings.gap == 0 {
                try mask.closeInteriorSeams(bytes)
            }
        }

        return mask
    }

    // A solid overlay needs no pixel-by-pixel color calculation.
    private func solidPNG(
        mask: inout FillMask,
        fullCanvas: Bool,
        over previous: CGImage?
    ) throws -> Data {
        let context = try bitmap(nil, width, height)
        if let previous {
            context.draw(previous, in: bounds)
        }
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

    private func encode(_ output: inout [UInt8]) throws -> Data {
        try output.withUnsafeMutableBytes { raw in
            let cg = try bitmap(raw.baseAddress, width, height)
            guard let image = cg.makeImage(),
                let data = UIImage(cgImage: image).pngData()
            else { throw FillMask.MaskError.allocation }
            return data
        }
    }

    private func reshape(
        _ source: [UInt8],
        into pixels: inout [UInt8],
        from start: CGPoint,
        to end: CGPoint
    ) throws {
        let dx = (end.x - start.x) * CGFloat(width)
        let dy = (end.y - start.y) * CGFloat(height)
        // Keep the displacement gradient below one to avoid folding the outline.
        let radius = max(CGFloat(min(width, height)) * 0.045, 2 * hypot(dx, dy))
        let cx = end.x * CGFloat(width) - 0.5
        let cy = end.y * CGFloat(height) - 0.5
        let vertical = settings.vertical
        for reflected in mirrored ? [false, true] : [false] {
            let flipX = reflected && !vertical
            let flipY = reflected && vertical
            let x0 = flipX ? CGFloat(width - 1) - cx : cx
            let y0 = flipY ? CGFloat(height - 1) - cy : cy
            let left = max(0, Int(floor(x0 - radius)))
            let right = min(width, Int(ceil(x0 + radius)) + 1)
            for y in max(
                0,
                Int(floor(y0 - radius))
            )..<min(height, Int(ceil(y0 + radius)) + 1) {
                try Task.checkCancellation()
                for x in left..<right {
                    let distance = hypot(CGFloat(x) - x0, CGFloat(y) - y0)
                    guard distance < radius else { continue }
                    if reflected
                        && distance >= hypot(CGFloat(x) - cx, CGFloat(y) - cy)
                    {
                        continue
                    }
                    let t = distance / radius
                    let weight = (1 - t) * (1 - t) * (1 + 2 * t)
                    let sx = CGFloat(x) - (flipX ? -dx : dx) * weight
                    let sy = CGFloat(y) - (flipY ? -dy : dy) * weight
                    let dest = (y * width + x) * 4
                    let ix = Int(settings.crisp ? sx.rounded() : floor(sx))
                    let iy = Int(settings.crisp ? sy.rounded() : floor(sy))
                    let fx = settings.crisp ? 0 : sx - CGFloat(ix)
                    let fy = settings.crisp ? 0 : sy - CGFloat(iy)
                    // Interpolate premultiplied components, treating off-canvas pixels as clear.
                    for channel in 0..<4 {
                        func sample(_ x: Int, _ y: Int) -> CGFloat {
                            guard x >= 0, y >= 0, x < width, y < height else {
                                return 0
                            }
                            return CGFloat(
                                source[(y * width + x) * 4 + channel]
                            )
                        }
                        let top =
                            sample(ix, iy) * (1 - fx) + sample(ix + 1, iy) * fx
                        let bottom =
                            sample(ix, iy + 1) * (1 - fx) + sample(
                                ix + 1,
                                iy + 1
                            ) * fx
                        pixels[dest + channel] = UInt8(
                            (top * (1 - fy) + bottom * fy).rounded()
                        )
                    }
                }
            }
        }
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
        if mode == .reshape {
            guard let start = points.first, let end = points.last, start != end,
                strokes.contains(where: { $0.side == side && $0.layer == layer }
                )
            else { return strokes }
            let source = try raster(strokes, layers: [layer])
            var pixels = source
            try reshape(source, into: &pixels, from: start, to: end)
            guard pixels != source else { return strokes }
            stroke.fillPNG = try encode(&pixels)
            stroke.opacity = 1
            stroke.points = []
            stroke.pixelArt = settings.crisp
            return strokes.filter { $0.side != side || $0.layer != layer } + [
                stroke
            ]
        }
        if settings.opacity == 0 { return strokes }
        if settings.vector && !mirrored {
            stroke.evenOdd = settings.evenOdd
            stroke.polygon = mode == .polygon
            return strokes + [stroke]
        }
        var output = flatten ? try raster(strokes, layers: [layer]) : []
        var mask: FillMask
        var fullCanvas = false
        var underInk = false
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
                if mode == .bucket, !flatten, settings.smooth, !settings.crisp,
                    settings.edgeExpansion == 0, settings.edgeFeather == 0,
                    layer == .base || layer == .sketch || layer == .image,
                    input[index(points.first ?? .zero) * 4 + 3] == 0
                {
                    underInk = true
                    // When sampling several layers, only overlap ink on this layer.
                    let ink =
                        layers == [layer]
                        ? input : try raster(strokes, layers: [layer])
                    try mask.coverInkEdge(ink)
                }
            }
        }
        if !fullCanvas && !mode.lighting && mode != .replace {
            try mask.adjust(
                by: Int(settings.edgeExpansion),
                feather: settings.crisp ? 0 : settings.edgeFeather
            )
            if mode.samples && mode != .bucket && settings.smooth
                && !settings.crisp
            {
                try mask.smoothBoundary()
            }
        }
        guard mask.pixels.contains(where: { $0 > 0 }) else { return strokes }
        if !flatten && (mode == .bucket || mode.path) {
            if mirrored && !fullCanvas {
                try mask.mirror(vertical: settings.vertical)
            }
            // Combine consecutive normal fills without rasterizing editable outlines.
            var result = strokes
            var previous: CGImage?
            let onLayer: (Stroke) -> Bool = {
                $0.side == side && $0.layer == layer
            }
            let candidate =
                underInk
                ? strokes.firstIndex(where: onLayer)
                : strokes.lastIndex(where: onLayer)
            if mode == .bucket,
                layer == .base || layer == .sketch || layer == .image,
                let i = candidate,
                !underInk || strokes[i].bucketUnderlay == true,
                strokes[i].brush == .fill, strokes[i].opacity == 1,
                strokes[i].rasterOffset == nil, strokes[i].flipped != true,
                strokes[i].pixelArt == settings.crisp,
                let data = strokes[i].fillPNG,
                let image = UIImage(data: data)?.cgImage,
                image.width == width, image.height == height
            {
                previous = image
                result.remove(at: i)
            }
            stroke.fillPNG = try solidPNG(
                mask: &mask,
                fullCanvas: fullCanvas,
                over: previous
            )
            stroke.points = []
            stroke.opacity = 1
            stroke.pixelArt = settings.crisp
            if underInk {
                stroke.bucketUnderlay = true
                result.insert(
                    stroke,
                    at: result.firstIndex(where: onLayer) ?? result.endIndex
                )
                return result
            }
            return result + [stroke]
        }
        guard try paint(mask, into: &output) else { return strokes }
        try Task.checkCancellation()
        stroke.fillPNG = try encode(&output)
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
