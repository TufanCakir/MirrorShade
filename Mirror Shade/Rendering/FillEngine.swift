import UIKit

nonisolated struct FillEngine {
    var layerSides: LayerSides = [:]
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
    var guides = WarpGuides()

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

    func raster(_ strokes: [Stroke], layers: Set<LayerKind>) throws
        -> [UInt8]
    {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard
            strokes.contains(where: {
                $0.appears(on: side, using: layerSides)
                    && layers.contains($0.layer)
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
                where stroke.appears(on: side, using: layerSides)
                    && stroke.layer == kind
                {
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
            if automaticEdges && base[3] == 0 && settings.gap == 0
                && settings.tolerance == 0
            {
                try mask.sealHairlineGaps(at: seed, rgba: bytes)
            }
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

    func encode(_ output: inout [UInt8]) throws -> Data {
        try output.withUnsafeMutableBytes { raw in
            let cg = try bitmap(raw.baseAddress, width, height)
            guard let image = cg.makeImage(),
                let data = UIImage(cgImage: image).pngData()
            else { throw FillMask.MaskError.allocation }
            return data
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
                strokes.contains(where: {
                    $0.appears(on: side, using: layerSides) && $0.layer == layer
                }
                )
            else { return strokes }
            return try warped(strokes, stroke: stroke, start: start, end: end)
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
                    $0.appears(on: side, using: layerSides)
                        && layers.contains($0.layer)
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
                    layer == .base || layer == .sketch || layer == .image
                {
                    let seed = index(points.first ?? .zero)
                    let active = strokes.filter {
                        $0.appears(on: side, using: layerSides)
                            && $0.layer == layer
                    }
                    let transparent = input[seed * 4 + 3] == 0
                    // Underpaint only beneath layers rendered above this fill.
                    // Including lower layers would cover their outlines.
                    let upper = LayerKind.allCases.drop(while: { $0 != layer })
                        .dropFirst()
                    let inkLayers = layers.intersection(
                        Set(upper).union([layer])
                    )
                    if let first = active.first, first.bucketUnderlay == true,
                        first.rasterOffset == nil, first.flipped != true,
                        first.opacity == 1, first.pixelArt == settings.crisp,
                        let data = first.fillPNG,
                        let image = UIImage(data: data)?.cgImage,
                        image.width == width, image.height == height
                    {
                        // Recolor the existing underlay beneath antialiased ink. Sampling
                        // the composite alone leaves the old color in partially covered pixels.
                        let ink = try raster(
                            strokes.filter { $0.id != first.id },
                            layers: inkLayers
                        )
                        if transparent
                            || (layers == inkLayers && ink[seed * 4 + 3] == 0
                                && !mask.pixels.indices.contains(where: {
                                    mask.pixels[$0] != 0
                                        && ink[$0 * 4 + 3] == 255
                                }))
                        {
                            underInk = true
                            try mask.coverInkEdge(ink)
                        }
                    } else if transparent {
                        underInk = true
                        let ink =
                            layers == inkLayers
                            ? input : try raster(strokes, layers: inkLayers)
                        try mask.coverInkEdge(ink)
                    }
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
                $0.appears(on: side, using: layerSides) && $0.layer == layer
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
            ? strokes.filter {
                !$0.appears(on: side, using: layerSides) || $0.layer != layer
            } : strokes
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
