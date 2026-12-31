import UIKit
import zlib

nonisolated enum DrawingUSDZ {
    enum Failure: Error { case empty, rendering }

    static func make(_ image: CGImage, depth: Float, name: String) throws -> URL
    {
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

        // Merge adjacent pixels into strips. Only exposed edges need side walls.
        var points = [String]()
        var uv = [String]()
        let unit = 0.2 / Float(max(w, h))
        func vertex(_ x: Int, _ y: Int, _ z: Float) {
            let px = (Float(x) - Float(w) / 2) * unit
            let py = (Float(h) / 2 - Float(y)) * unit
            points.append("(\(px),\(py),\(z))")
            uv.append("(\(Float(x) / Float(w)),\(1 - Float(y) / Float(h)))")
        }
        let z = depth / 2
        func wall(_ a: Int, _ b: Int, _ c: Int, _ d: Int) {
            vertex(a, b, z)
            vertex(a, b, -z)
            vertex(c, d, -z)
            vertex(c, d, z)
        }
        for y in 0..<h {
            try Task.checkCancellation()
            var x = 0
            while x < w {
                guard filled(x, y) else {
                    x += 1
                    continue
                }
                let left = x
                while filled(x, y) { x += 1 }
                vertex(left, y, z)
                vertex(left, y + 1, z)
                vertex(x, y + 1, z)
                vertex(x, y, z)
                vertex(left, y, -z)
                vertex(x, y, -z)
                vertex(x, y + 1, -z)
                vertex(left, y + 1, -z)
                wall(left, y, left, y + 1)
                wall(x, y + 1, x, y)
                for offset in [-1, 1] {
                    var i = left
                    while i < x {
                        if filled(i, y + offset) {
                            i += 1
                            continue
                        }
                        let start = i
                        while i < x && !filled(i, y + offset) { i += 1 }
                        if offset < 0 {
                            wall(i, y, start, y)
                        } else {
                            wall(start, y + 1, i, y + 1)
                        }
                    }
                }
            }
        }
        guard !points.isEmpty else { throw Failure.empty }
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
                    int[] faceVertexCounts = [\(Array(repeating: "4", count: points.count / 4).joined(separator: ","))]
                    int[] faceVertexIndices = [\(points.indices.map(String.init).joined(separator: ","))]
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
