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
        let points: [SIMD2<Float>]
    }

    struct Settings: Equatable, Sendable {
        var clip: StudioRig?
        var inflate = false
        var strength: Float = 0.9
        var bevel: Float = 0.2
        var smoothness: Float = 0.6
        var roughness: Float = 0.5
        var resolution = 256
        var strokes: [Stroke] = []
    }

    static func make(
        _ image: CGImage,
        depth: Float,
        name: String,
        settings: Settings,
        sourceFiles: Bool = false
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
            let coord = "(\(p.x / Float(w)),\(1 - p.y / Float(h)))"
            uv.append(coord)
            uv.append(coord)
        }
        // Store strokes in drawing coordinates so changing resolution or depth
        // replays the same edits on both sides before normals and skinning.
        for stroke in settings.strokes {
            try Task.checkCancellation()
            guard let start = stroke.points.first, let end = stroke.points.last,
                stroke.radius > 0
            else { continue }
            // Bound displacement to keep neighboring vertices from folding over.
            let delta = end - start
            let limit = stroke.radius * 0.45
            let drag = delta * (limit / max(limit, simd_length(delta)))
            let centers = stroke.brush == .move ? [start] : stroke.points
            let radiusSquared = stroke.radius * stroke.radius

            // Index the stroke, not the original grid. Later brushes must hit
            // vertices at their new positions after moving or inflating them.
            func cell(_ point: SIMD2<Float>) -> SIMD2<Int> {
                SIMD2(
                    Int(floor(point.x / stroke.radius)),
                    Int(floor(point.y / stroke.radius))
                )
            }
            var bins: [SIMD2<Int>: [SIMD2<Float>]] = [:]
            for center in centers {
                let key = cell(center)
                for y in -1...1 {
                    for x in -1...1 {
                        bins[key &+ SIMD2(x, y), default: []].append(center)
                    }
                }
            }
            var hits: [(index: Int, weight: Float, radial: SIMD2<Float>)] = []
            var weightedHeight: Float = 0
            var totalWeight: Float = 0
            for i in active {
                let p = positions[mapping[i]]
                let point = SIMD2(p.x, p.y)
                guard let candidates = bins[cell(point)] else { continue }
                var best = radiusSquared
                var radial = SIMD2<Float>.zero
                for center in candidates {
                    let offset = point - center
                    let distance = simd_length_squared(offset)
                    if distance < best {
                        best = distance
                        radial = offset
                    }
                }
                guard best < radiusSquared else { continue }
                let t = 1 - best / radiusSquared
                let weight = t * t
                hits.append((i, weight, radial))
                weightedHeight += p.z * weight
                totalWeight += weight
            }
            guard totalWeight > 0 else { continue }
            let plane = weightedHeight / totalWeight
            for _ in 0..<(stroke.brush == .smooth ? 4 : 1) {
                try Task.checkCancellation()
                let previous = positions
                for (i, weight, radial) in hits {
                    let j = mapping[i]
                    var p = previous[j]
                    switch stroke.brush {
                    case .raise:
                        p.z = min(depth, p.z + depth * 0.12 * weight)
                    case .lower:
                        p.z = max(
                            min(p.z, depth * 0.01),
                            p.z - depth * 0.12 * weight
                        )
                    case .move:
                        p.x += drag.x * weight
                        p.y += drag.y * weight
                    case .flatten:
                        p.z += (plane - p.z) * weight
                    case .inflate:
                        p.x += radial.x * 0.35 * weight
                        p.y += radial.y * 0.35 * weight
                        p.z = min(depth, p.z + depth * 0.18 * weight)
                    case .smooth:
                        let neighbors =
                            links[i].isEmpty
                            ? [i - 1, i + 1, i - stride, i + stride] : links[i]
                        guard neighbors.count == 2 || links[i].isEmpty else {
                            continue
                        }
                        var mean = SIMD3<Float>.zero
                        for neighbor in neighbors {
                            mean += previous[mapping[neighbor]]
                        }
                        mean /= Float(neighbors.count)
                        if links[i].isEmpty {
                            mean.x = p.x
                            mean.y = p.y
                        }
                        p += (mean - p) * (0.45 * weight)
                    }
                    positions[j] = p
                    positions[j + 1] = [p.x, p.y, -p.z]
                }
            }
        }
        let indices = faces.map { mapping[$0 / 2] + $0 % 2 }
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
                        interpolation = "vertex"
                    )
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
        // Bake the tint into the texture for viewers that ignore USD shader scaling.
        var texture = UIImage(cgImage: image)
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
