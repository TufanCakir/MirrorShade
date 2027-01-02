import UIKit
import simd
import zlib

nonisolated enum DrawingUSDZ {
    enum Failure: Error { case empty, rendering }

    struct Stroke: Equatable, Sendable {
        enum Brush: CaseIterable, Sendable {
            case smooth, raise, lower, move, flatten, inflate
        }
        let brush: Brush
        let radius: Float
        let strength: Float
        let depth: Float
        let points: [Hit]
        var drag = SIMD3<Float>.zero
    }

    struct Hit: Equatable, Sendable {
        enum Side: Sendable { case front, back, rim }
        let point: SIMD3<Float>
        let normal: SIMD3<Float>
        let side: Side
    }

    // Test only nearby blocks of quads. This uses the same unsmoothed triangle
    // planes as the rendered surface, independent of collision shapes or bones.
    struct Surface: Sendable {
        let vertices: [SIMD3<Float>]
        let indices: [Int]
        private var blocks: [(Range<Int>, SIMD3<Float>, SIMD3<Float>)] = []

        init(vertices: [SIMD3<Float>], indices: [Int]) {
            self.vertices = vertices
            self.indices = indices
            for first in stride(from: 0, to: indices.count, by: 256) {
                let range = first..<min(first + 256, indices.count)
                var low = vertices[indices[first]]
                var high = low
                for index in range {
                    let p = vertices[indices[index]]
                    low = simd_min(low, p)
                    high = simd_max(high, p)
                }
                blocks.append((range, low, high))
            }
        }

        func hit(origin: SIMD3<Float>, direction: SIMD3<Float>) -> Hit? {
            var nearest = Float.infinity
            var result: Hit?
            var inverse = direction
            for axis in 0..<3 {
                inverse[axis] =
                    abs(direction[axis]) < 1e-10 ? 1e10 : 1 / direction[axis]
            }
            for (range, low, high) in blocks {
                let a = (low - 0.000001 - origin) * inverse
                let b = (high + 0.000001 - origin) * inverse
                guard
                    max(0, simd_min(a, b).max())
                        <= min(nearest, simd_max(a, b).min())
                else { continue }
                for i in stride(
                    from: range.lowerBound,
                    to: range.upperBound,
                    by: 4
                ) {
                    let v = vertices[indices[i]]
                    let offset = origin - v
                    for k in 1...2 {
                        let e = vertices[indices[i + k]] - v
                        let f = vertices[indices[i + k + 1]] - v
                        let p = simd_cross(direction, f)
                        let det = simd_dot(e, p)
                        guard det > 1e-12 else { continue }
                        let u = simd_dot(offset, p) / det
                        guard u >= 0, u <= 1 else { continue }
                        let q = simd_cross(offset, e)
                        let w = simd_dot(direction, q) / det
                        guard w >= 0, u + w <= 1 else { continue }
                        let t = simd_dot(f, q) / det
                        guard t >= 0, t < nearest else { continue }
                        nearest = t
                        let rim = indices[i] % 2 != indices[i + 1] % 2
                        result = Hit(
                            point: origin + direction * t,
                            normal: simd_normalize(simd_cross(e, f)),
                            side: rim
                                ? .rim
                                : (indices[i].isMultiple(of: 2)
                                    ? .front : .back)
                        )
                    }
                }
            }
            return result
        }
    }

    struct Settings: Equatable, Sendable {
        var clip: StudioRig?
        var inflate = false
        var strength: Float = 0.9
        var bevel: Float = 0.35
        var smoothness: Float = 0.6
        var roughness: Float = 0.5
        var resolution = 256
        var strokes: [Stroke] = []
    }

    static func automaticReverse(of image: CGImage) throws -> CGImage {
        let w = image.width
        let h = image.height
        guard
            let context = CGContext(
                data: nil,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: 4 * w,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ),
            let data = context.data
        else { throw Failure.rendering }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let alpha = data.assumingMemoryBound(to: UInt8.self)
        return try withExtendedLifetime(context) {
            try reverseBase(pixels: alpha, width: w, height: h, bleed: 0)
        }
    }

    // Sample one dominant color per horizontal span. Ignore the outline and
    // central facial details, and keep disconnected limbs independent.
    private static func reverseBase(
        pixels: UnsafePointer<UInt8>,
        width: Int,
        height: Int,
        bleed: Int = 1
    ) throws -> CGImage {
        guard
            let bitmap = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ), let output = bitmap.data?.assumingMemoryBound(to: UInt8.self)
        else { throw Failure.rendering }

        var counts = [Int: Int]()
        for y in 0..<height {
            try Task.checkCancellation()
            let row = y * width
            func visible(_ x: Int) -> Bool { pixels[4 * (row + x) + 3] >= 32 }
            var x = 0
            while x < width {
                guard visible(x) else {
                    x += 1
                    continue
                }
                let start = x
                while x < width && visible(x) { x += 1 }
                let length = x - start
                let inset = length / 12
                let band = max(inset + 1, length / 4)
                counts.removeAll(keepingCapacity: true)
                var best = 0
                var color = 0
                for offset in inset..<band {
                    for sample in [start + offset, x - 1 - offset] {
                        let i = (row + sample) * 4
                        let alpha = Int(pixels[i + 3])
                        let r = min(255, Int(pixels[i]) * 255 / alpha)
                        let g = min(255, Int(pixels[i + 1]) * 255 / alpha)
                        let b = min(255, Int(pixels[i + 2]) * 255 / alpha)
                        let rgb = r << 16 | g << 8 | b
                        let key = rgb & 0xF0F0F0
                        let score = counts[key, default: 0] + alpha
                        counts[key] = score
                        if score > best {
                            best = score
                            color = rgb
                        }
                    }
                }
                // Bleed one pixel past the silhouette for filtered edge samples.
                for column in max(0, start - bleed)..<min(width, x + bleed) {
                    let i = (row + column) * 4
                    output[i] = UInt8(color >> 16)
                    output[i + 1] = UInt8(truncatingIfNeeded: color >> 8)
                    output[i + 2] = UInt8(truncatingIfNeeded: color)
                    output[i + 3] = 255
                }
            }
        }
        guard let image = bitmap.makeImage() else { throw Failure.rendering }
        return image
    }

    static func make(
        _ image: CGImage,
        reverseImage: CGImage? = nil,
        previewOnly: Bool = false,
        depth: Float,
        name: String,
        settings: Settings,
        sourceFiles: Bool = false,
        capture: ((Surface) -> Void)? = nil
    ) throws -> URL {
        let scale = min(
            1,
            Double(min(320, settings.resolution))
                / Double(max(image.width, image.height))
        )
        let w = max(1, Int(Double(image.width) * scale))
        let h = max(1, Int(Double(image.height) * scale))
        guard
            let context = CGContext(
                data: nil,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: 4 * w,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ),
            let data = context.data
        else { throw Failure.rendering }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let alpha = data.assumingMemoryBound(to: UInt8.self)
        func filled(_ x: Int, _ y: Int) -> Bool {
            x >= 0 && x < w && y >= 0 && y < h
                && alpha[4 * (y * w + x) + 3] >= 32
        }

        // Each grid corner has a front and back vertex. Track contour edges
        // separately so inner holes and disconnected shapes keep their outlines.
        let stride = w + 1
        let count = stride * (h + 1)
        var links = [[Int]](repeating: [], count: count)
        var used = [Bool](repeating: false, count: count)
        var faces = [Int]()
        func wall(_ a: Int, _ b: Int) {
            links[a].append(b)
            links[b].append(a)
            faces.append(contentsOf: [2 * a, 2 * a + 1, 2 * b + 1, 2 * b])
        }
        for y in 0..<h {
            try Task.checkCancellation()
            for x in 0..<w where filled(x, y) {
                let a = y * stride + x
                let b = a + stride
                let c = b + 1
                let d = a + 1
                used[a] = true
                used[b] = true
                used[c] = true
                used[d] = true
                faces.append(contentsOf: [
                    2 * a, 2 * b, 2 * c, 2 * d, 2 * a + 1, 2 * d + 1, 2 * c + 1,
                    2 * b + 1,
                ])
                if !filled(x - 1, y) { wall(a, b) }
                if !filled(x, y + 1) { wall(b, c) }
                if !filled(x + 1, y) { wall(c, d) }
                if !filled(x, y - 1) { wall(d, a) }
            }
        }
        guard !faces.isEmpty else { throw Failure.empty }
        let active = used.indices.filter { used[$0] }
        let interior = active.filter { links[$0].isEmpty }
        // Two chamfer passes measure distance to the nearest rim, including holes.
        // Interior vertices always have a complete one-ring neighborhood.
        var distance = [Float](repeating: 0, count: count)
        let strength = settings.inflate ? settings.strength : 0
        if strength > 0 || settings.bevel > 0 {
            for i in interior {
                let axial = min(distance[i - 1], distance[i - stride]) + 1
                let diagonal =
                    min(distance[i - stride - 1], distance[i - stride + 1])
                    + 1.414214
                distance[i] = min(axial, diagonal)
            }
            for i in interior.reversed() {
                let axial = min(distance[i + 1], distance[i + stride]) + 1
                let diagonal =
                    min(distance[i + stride - 1], distance[i + stride + 1])
                    + 1.414214
                distance[i] = min(distance[i], axial, diagonal)
            }
            // Symmetric filtering softens ridges without moving the boundary.
            var buffer = distance
            for _ in 0..<Int(settings.smoothness * 20) {
                try Task.checkCancellation()
                for i in interior {
                    let horizontal = distance[i - 1] + distance[i + 1]
                    let vertical = distance[i - stride] + distance[i + stride]
                    buffer[i] = (horizontal + vertical + 4 * distance[i]) / 8
                }
                swap(&distance, &buffer)
            }
        }
        let peak = distance.max() ?? 0
        let radius = min(peak, settings.bevel * Float(max(w, h)) * 0.055)
        func rounded(_ t: Float) -> Float {
            sqrt(max(0, t * (2 - t)))
        }
        let unit = 0.2 / Float(max(w, h))
        func location(_ i: Int) -> SIMD2<Float> {
            SIMD2(Float(i % stride), Float(i / stride))
        }
        var positions = [SIMD3<Float>]()
        var uv = [String]()
        var mapping = [Int](repeating: 0, count: count)
        for i in active {
            var p = location(i)
            // Smooth staircase corners, leaving ambiguous diagonal contacts fixed.
            if links[i].count == 2 {
                let midpoint =
                    (location(links[i][0]) + location(links[i][1])) / 2
                p += (midpoint - p) * (0.8 * settings.smoothness)
            }
            let px = (p.x - Float(w) / 2) * unit
            let py = (Float(h) / 2 - p.y) * unit
            let dome = peak > 0 ? rounded(distance[i] / peak) : 1
            let rim = radius > 0 ? rounded(min(1, distance[i] / radius)) : 1
            let bevel = 1 - settings.bevel * 0.75 * (1 - rim)
            let profile = bevel * (1 - 0.95 * strength * (1 - dome))
            let z = depth * profile / 2
            mapping[i] = positions.count
            positions.append([px, py, z])
            positions.append([px, py, -z])
            let u = p.x / Float(w) * 0.5
            let v = 1 - p.y / Float(h)
            uv.append("(\(u),\(v))")
            uv.append("(\(0.5 + u),\(v))")
        }
        // Replay in the physical dimensions used when the stroke was made.
        // Front and back retain separate vertices. A rim stroke moves the edge.
        for stroke in settings.strokes {
            try Task.checkCancellation()
            guard !stroke.points.isEmpty, stroke.radius > 0, stroke.strength > 0
            else { continue }
            let scale = SIMD3<Float>(1, 1, stroke.depth / depth)
            let limit = stroke.radius * 0.45
            let drag =
                stroke.drag * (limit / max(limit, simd_length(stroke.drag)))
            func cell(_ p: SIMD3<Float>) -> SIMD2<Int> {
                SIMD2(
                    Int(floor(p.x / stroke.radius)),
                    Int(floor(p.y / stroke.radius))
                )
            }
            var bins: [SIMD2<Int>: [Hit]] = [:]
            for sample in stroke.points {
                let key = cell(sample.point)
                for y in -1...1 {
                    for x in -1...1 {
                        bins[key &+ SIMD2(x, y), default: []].append(sample)
                    }
                }
            }
            var hits: [(Int, Int, Float, Hit)] = []
            var heights = [Float](repeating: 0, count: 3)
            var totals = heights
            var axes = [SIMD3<Float>](repeating: .zero, count: 3)
            for i in active {
                for side in 0...1 {
                    let j = mapping[i] + side
                    let p = positions[j] * scale
                    guard let candidates = bins[cell(p)] else { continue }
                    var best = stroke.radius * stroke.radius
                    var closest: Hit?
                    for sample in candidates {
                        var offset = p - sample.point
                        switch sample.side {
                        case .front: if side != 0 { continue }
                        case .back: if side != 1 { continue }
                        case .rim:
                            guard !links[i].isEmpty else { continue }
                            offset.z = 0
                        }
                        let d = simd_length_squared(offset)
                        if d < best {
                            best = d
                            closest = sample
                        }
                    }
                    guard let hit = closest else { continue }
                    let t = 1 - best / (stroke.radius * stroke.radius)
                    let weight = t * t
                    let group = hit.side == .rim ? 2 : side
                    if totals[group] == 0 { axes[group] = hit.normal }
                    heights[group] += simd_dot(p, axes[group]) * weight
                    totals[group] += weight
                    hits.append((i, j, weight, hit))
                }
            }
            for _ in 0..<(stroke.brush == .smooth ? 4 : 1) {
                try Task.checkCancellation()
                let previous = positions
                for (i, j, falloff, hit) in hits {
                    let side = j % 2
                    let weight = falloff * stroke.strength
                    var p = previous[j] * scale
                    let amount = min(stroke.depth * 0.12, stroke.radius * 0.2)
                    switch stroke.brush {
                    case .raise, .lower:
                        let sign: Float = stroke.brush == .raise ? 1 : -1
                        p += hit.normal * (sign * amount * weight)
                    case .move:
                        p += drag * weight
                    case .flatten:
                        let group = hit.side == .rim ? 2 : side
                        let axis = axes[group]
                        let plane = heights[group] / totals[group]
                        p += axis * ((plane - simd_dot(p, axis)) * weight)
                    case .inflate:
                        var radial = p - hit.point
                        if hit.side == .rim { radial.z = 0 }
                        p +=
                            (radial * 0.35 + hit.normal * (amount * 1.5))
                            * weight
                    case .smooth:
                        let neighbors =
                            links[i].isEmpty
                            ? [i - 1, i + 1, i - stride, i + stride] : links[i]
                        guard neighbors.count == 2 || links[i].isEmpty else {
                            continue
                        }
                        var mean = SIMD3<Float>.zero
                        for neighbor in neighbors {
                            mean += previous[mapping[neighbor] + side]
                        }
                        mean = mean * scale / Float(neighbors.count)
                        p += (mean - p) * (0.45 * weight)
                    }
                    p.z = side == 0 ? max(0.000001, p.z) : min(-0.000001, p.z)
                    positions[j] = p / scale
                }
            }
        }
        let indices = faces.map { mapping[$0 / 2] + $0 % 2 }
        capture?(Surface(vertices: positions, indices: indices))
        // Keep rim quads on the front edge so they never sample across the atlas.
        var uvIndices = indices
        for i in Swift.stride(from: 0, to: indices.count, by: 4) {
            let face = i..<(i + 4)
            if indices[face].contains(where: { $0.isMultiple(of: 2) }) {
                for j in face { uvIndices[j] &= ~1 }
            }
        }
        func tuple(_ v: SIMD3<Float>) -> String { "(\(v.x),\(v.y),\(v.z))" }
        let points = positions.map(tuple)
        var shading = ""
        if peak > 0 || !settings.strokes.isEmpty {
            var normals = [SIMD3<Float>](
                repeating: .zero,
                count: positions.count
            )
            for i in Swift.stride(from: 0, to: indices.count, by: 4) {
                let a = positions[indices[i + 2]] - positions[indices[i]]
                let b = positions[indices[i + 3]] - positions[indices[i + 1]]
                let normal = simd_cross(a, b)
                for j in i..<(i + 4) { normals[indices[j]] += normal }
            }
            let values = normals.map {
                tuple(
                    simd_length_squared($0) > 0
                        ? simd_normalize($0) : [0, 0, 1]
                )
            }
            shading =
                "normal3f[] normals = [\(values.joined(separator: ","))] (interpolation = \"vertex\")"
        }
        try Task.checkCancellation()
        let skeleton = try settings.clip.map {
            try StudioSkeleton(
                $0,
                positions: positions,
                width: w,
                height: h,
                unit: unit
            )
        }
        let timing =
            settings.clip.map {
                "startTimeCode = 0\nendTimeCode = 24\ntimeCodesPerSecond = \(24 * $0.speed)"
            } ?? ""
        let scene = """
            #usda 1.0
            (
                defaultPrim = "Drawing"
                metersPerUnit = 1
                upAxis = "Y"
            \(timing)
            )
            def \(skeleton == nil ? "Xform" : "SkelRoot") "Drawing" {
                \(skeleton?.definition ?? "")
                def Mesh "Shape" (
                    prepend apiSchemas = ["MaterialBindingAPI"\(skeleton == nil ? "" : ", \"SkelBindingAPI\"")]
                ) {
                    \(skeleton?.binding ?? "")
                    point3f[] points = [\(points.joined(separator: ","))]
                    \(shading)
                    int[] faceVertexCounts = [\(Array(repeating: "4", count: indices.count / 4).joined(separator: ","))]
                    int[] faceVertexIndices = [\(indices.map(String.init).joined(separator: ","))]
                    texCoord2f[] primvars:st = [\(uv.joined(separator: ","))] (
                        interpolation = "faceVarying"
                    )
                    int[] primvars:st:indices = [\(uvIndices.map(String.init).joined(separator: ","))]
                    uniform token subdivisionScheme = "none"
                    rel material:binding = </Drawing/Ink>
                }
                def Material "Ink" {
                    token outputs:surface.connect = </Drawing/Ink/Surface.outputs:surface>
                    def Shader "Surface" {
                        uniform token info:id = "UsdPreviewSurface"
                        float inputs:metallic = \(settings.clip?.skin == .metal ? 0.9 : 0.0)
                        float inputs:roughness = \(settings.roughness)
                        color3f inputs:diffuseColor.connect = </Drawing/Ink/Image.outputs:rgb>
                        token outputs:surface
                    }
                    def Shader "Image" {
                        uniform token info:id = "UsdUVTexture"
                        asset inputs:file = @ink.png@
                        float2 inputs:st.connect = </Drawing/Ink/UV.outputs:result>
                        float3 outputs:rgb
                    }
                    def Shader "UV" {
                        uniform token info:id = "UsdPrimvarReader_float2"
                        string inputs:varname = "st"
                        float2 outputs:result
                    }
                }
            }
            """
        let automaticBack = try reverseBase(pixels: alpha, width: w, height: h)
        let front = UIImage(cgImage: image)
        try Task.checkCancellation()
        // Only downsample preview textures. Geometry uses the original image.
        let ratio =
            previewOnly
            ? min(1, 1024 / max(front.size.width, front.size.height)) : 1
        let faceSize = CGSize(
            width: max(1, (front.size.width * ratio).rounded()),
            height: max(1, (front.size.height * ratio).rounded())
        )
        let backRect = CGRect(
            origin: CGPoint(x: faceSize.width, y: 0),
            size: faceSize
        )
        let atlasFormat = UIGraphicsImageRendererFormat()
        atlasFormat.scale = 1
        var texture = UIGraphicsImageRenderer(
            size: CGSize(width: backRect.maxX, height: backRect.height),
            format: atlasFormat
        ).image { context in
            front.draw(in: CGRect(origin: .zero, size: faceSize))
            context.cgContext.interpolationQuality = .high
            UIImage(cgImage: automaticBack).draw(in: backRect)
            if let reverseImage {
                UIImage(cgImage: reverseImage).draw(in: backRect)
            }
        }
        if let skin = settings.clip?.skin,
            skin == .crimson || skin == .shadow || skin == .custom
        {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let rect = CGRect(origin: .zero, size: texture.size)
            let original = texture
            texture = UIGraphicsImageRenderer(size: rect.size, format: format)
                .image { context in
                    original.draw(in: rect)
                    let custom =
                        settings.clip?.tint ?? SIMD4(0.35, 0.3, 0.9, 0.6)
                    let rgba =
                        skin == .custom
                        ? custom
                        : skin == .crimson
                            ? SIMD4(0.9, 0.04, 0.14, 0.62)
                            : SIMD4(0.08, 0.04, 0.18, 0.8)
                    UIColor(
                        red: rgba.x,
                        green: rgba.y,
                        blue: rgba.z,
                        alpha: rgba.w
                    ).setFill()
                    context.cgContext.setBlendMode(.sourceAtop)
                    context.cgContext.fill(rect)
                }
        }
        try Task.checkCancellation()
        guard let png = texture.pngData() else {
            throw Failure.rendering
        }
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true
        )
        if sourceFiles {
            let source = folder.appending(path: "drawing.usda")
            try png.write(to: folder.appending(path: "ink.png"))
            try Data(scene.utf8).write(to: source)
            return source
        }
        let url = folder.appending(path: "\(name).usdz")
        try package([("drawing.usda", Data(scene.utf8)), ("ink.png", png)])
            .write(to: url, options: .atomic)
        return url
    }

    // USDZ requires uncompressed ZIP entries with 64-byte aligned payloads.
    static func package(_ files: [(String, Data)]) -> Data {
        var archive = Data()
        var directory = Data()
        func words(_ values: Int...) -> Data {
            var bytes = Data()
            for value in values {
                bytes.append(UInt8(truncatingIfNeeded: value))
                bytes.append(UInt8(truncatingIfNeeded: value >> 8))
            }
            return bytes
        }
        for (name, data) in files {
            let offset = archive.count
            let length = name.utf8.count
            let padding = (64 - (offset + 34 + length) % 64) % 64
            let crc = data.withUnsafeBytes {
                Int(
                    crc32(
                        0,
                        $0.bindMemory(to: UInt8.self).baseAddress,
                        UInt32(data.count)
                    )
                )
            }
            let size = data.count
            let header = words(
                20,
                0,
                0,
                0,
                33,
                crc,
                crc >> 16,
                size,
                size >> 16,
                size,
                size >> 16,
                length
            )
            archive += words(0x4b50, 0x0403) + header + words(padding + 4)
            archive +=
                Data(name.utf8) + words(0x1986, padding)
                + Data(repeating: 0, count: padding)
            archive += data
            directory += words(0x4b50, 0x0201, 20) + header
            directory +=
                words(0, 0, 0, 0, 0, 0, offset, offset >> 16) + Data(name.utf8)
        }
        let start = archive.count
        archive += directory
        archive += words(
            0x4b50,
            0x0605,
            0,
            0,
            files.count,
            files.count,
            directory.count,
            directory.count >> 16,
            start,
            start >> 16,
            0
        )
        return archive
    }
}
