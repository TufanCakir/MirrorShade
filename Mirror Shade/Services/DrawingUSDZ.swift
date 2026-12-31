import UIKit
import simd
import zlib

nonisolated enum DrawingUSDZ {
    enum Failure: Error { case empty, rendering }

    static func make(
        _ image: CGImage,
        depth: Float,
        name: String,
        inflate: Bool = false
    ) throws -> URL {
        let scale = min(1, 256 / Double(max(image.width, image.height)))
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
        var pressure = [Float](repeating: 0, count: count)
        if inflate {
            // Relax a Poisson surface with the silhouette pinned to zero.
            // Square-root height gives a rounded profile near the rim.
            for _ in 0..<100 {
                try Task.checkCancellation()
                for i in interior {
                    let horizontal = pressure[i - 1] + pressure[i + 1]
                    let vertical = pressure[i - stride] + pressure[i + stride]
                    let target = (horizontal + vertical + 1) * 0.25
                    pressure[i] += 1.85 * (target - pressure[i])
                }
            }
        }
        let peak = pressure.max() ?? 0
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
                p += (midpoint - p) * 0.5
            }
            let px = (p.x - Float(w) / 2) * unit
            let py = (Float(h) / 2 - p.y) * unit
            let profile =
                peak > 0 ? 0.08 + 0.92 * sqrt(max(0, pressure[i]) / peak) : 1
            let z = depth * profile / 2
            mapping[i] = positions.count
            positions.append([px, py, z])
            positions.append([px, py, -z])
            let coord = "(\(p.x / Float(w)),\(1 - p.y / Float(h)))"
            uv.append(coord)
            uv.append(coord)
        }
        let indices = faces.map { mapping[$0 / 2] + $0 % 2 }
        func tuple(_ v: SIMD3<Float>) -> String { "(\(v.x),\(v.y),\(v.z))" }
        let points = positions.map(tuple)
        var shading = ""
        if inflate {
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
        let scene = """
            #usda 1.0
            (
                defaultPrim = "Drawing"
                metersPerUnit = 1
                upAxis = "Y"
            )
            def Xform "Drawing" {
                def Mesh "Shape" (
                    prepend apiSchemas = ["MaterialBindingAPI"]
                ) {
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
        guard let png = UIImage(cgImage: image).pngData() else {
            throw Failure.rendering
        }
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true
        )
        let url = folder.appending(path: "\(name).usdz")
        try package([("drawing.usda", Data(scene.utf8)), ("ink.png", png)])
            .write(to: url, options: .atomic)
        return url
    }

    // USDZ requires uncompressed ZIP entries with 64-byte aligned payloads.
    private static func package(_ files: [(String, Data)]) -> Data {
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
