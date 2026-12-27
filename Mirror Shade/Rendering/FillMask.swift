import Accelerate
import Foundation

nonisolated struct FillMask {
    let width: Int
    let height: Int
    var pixels: [UInt8]

    init(_ width: Int, _ height: Int, value: UInt8 = 0) {
        self.width = width
        self.height = height
        pixels = Array(repeating: value, count: width * height)
    }

    mutating func select(
        _ bytes: [UInt8],
        matching base: [UInt8],
        tolerance: Int,
        silhouette: Bool
    ) throws {
        guard bytes.count == pixels.count * 4, base.count == 4 else {
            throw MaskError.allocation
        }
        for y in 0..<height {
            try Task.checkCancellation()
            for i in (y * width)..<((y + 1) * width) {
                let j = i * 4
                if silhouette {
                    pixels[i] = bytes[j + 3] == 0 ? 0 : 255
                } else if abs(Int(bytes[j + 3]) - Int(base[3])) <= tolerance
                    && abs(Int(bytes[j]) - Int(base[0])) <= tolerance
                    && abs(Int(bytes[j + 1]) - Int(base[1])) <= tolerance
                    && abs(Int(bytes[j + 2]) - Int(base[2])) <= tolerance
                {
                    pixels[i] = 255
                } else {
                    pixels[i] = 0
                }
            }
        }
    }

    func reflected(_ i: Int, vertical: Bool) -> Int {
        vertical
            ? (height - 1 - i / width) * width + i % width
            : i - i % width + width - 1 - i % width
    }

    mutating func mirror(vertical: Bool) throws {
        for y in 0..<height {
            try Task.checkCancellation()
            for i in (y * width)..<((y + 1) * width) {
                let j = reflected(i, vertical: vertical)
                if j <= i { continue }
                let union = max(pixels[i], pixels[j])
                pixels[i] = union
                pixels[j] = union
            }
        }
    }

    // Four-way connectivity keeps diagonally touching regions separate.
    mutating func connected(to seed: Int, gap: Int) throws {
        guard pixels.indices.contains(seed), pixels[seed] != 0 else {
            pixels = Array(repeating: 0, count: pixels.count)
            return
        }
        let radius = (gap + 1) / 2
        if radius > 0 {
            let distance = try distances(inside: true, border: false)
            guard distance[seed] > radius * 3 else { throw MaskError.nearEdge }
            for i in pixels.indices where distance[i] <= radius * 3 {
                pixels[i] = 0
            }
        }
        try Task.checkCancellation()
        let status = pixels.withUnsafeMutableBytes { raw in
            var buffer = vImage_Buffer(
                data: raw.baseAddress,
                height: vImagePixelCount(height),
                width: vImagePixelCount(width),
                rowBytes: width
            )
            return vImageFloodFill_Planar8(
                &buffer,
                nil,
                vImagePixelCount(seed % width),
                vImagePixelCount(seed / width),
                1,
                4,
                vImage_Flags(kvImageNoFlags)
            )
        }
        guard status == kvImageNoError else { throw MaskError.allocation }
        try Task.checkCancellation()
        for i in pixels.indices { pixels[i] = pixels[i] == 1 ? 255 : 0 }
        if radius > 0 { try adjust(by: radius, feather: 0) }
    }

    private var touchesBorder: Bool {
        guard width > 0, height > 0 else { return false }
        if pixels.prefix(width).contains(255)
            || pixels.suffix(width).contains(255)
        {
            return true
        }
        return (0..<height).contains { y in
            pixels[y * width] == 255 || pixels[(y + 1) * width - 1] == 255
        }
    }

    // Only seal one-pixel breaks when the original fill escaped to the border
    // and the new selection encloses the seed. Keep deliberate open areas intact.
    mutating func sealHairlineGaps(at seed: Int, rgba: [UInt8]) throws {
        guard width > 2, height > 2, touchesBorder,
            seed >= width, seed < pixels.count - width,
            seed % width > 0, seed % width < width - 1
        else { return }
        var candidate = self
        var changed = false
        for y in 1..<(height - 1) {
            try Task.checkCancellation()
            for x in 1..<(width - 1) {
                let i = y * width + x
                guard pixels[i] == 255, i != seed else { continue }
                let horizontal =
                    rgba[(i - 1) * 4 + 3] >= 128 && rgba[(i + 1) * 4 + 3] >= 128
                let vertical =
                    rgba[(i - width) * 4 + 3] >= 128
                    && rgba[(i + width) * 4 + 3] >= 128
                if horizontal || vertical {
                    candidate.pixels[i] = 0
                    changed = true
                }
            }
        }
        guard changed else { return }
        try candidate.connected(to: seed, gap: 0)
        guard !candidate.touchesBorder else { return }
        // Restore the gap pixel on the inside without crossing the barrier.
        for i in pixels.indices
        where pixels[i] == 255 && candidate.pixels[i] == 0 {
            if (i % width > 0 && candidate.pixels[i - 1] == 255)
                || (i % width < width - 1 && candidate.pixels[i + 1] == 255)
                || (i >= width && candidate.pixels[i - width] == 255)
                || (i + width < pixels.count
                    && candidate.pixels[i + width] == 255)
            {
                candidate.pixels[i] = 254
            }
        }
        pixels = candidate.pixels.map { $0 == 254 ? 255 : $0 }
    }

    enum MaskError: Error { case nearEdge, allocation }

    // Two-pass 3–4 chamfer transform. Holes count as boundaries too.
    func distances(inside: Bool, border: Bool = true) throws -> [Int32] {
        let w = width
        var d = [Int32](repeating: 0, count: pixels.count)
        for y in 0..<height {
            try Task.checkCancellation()
            for x in 0..<w {
                let i = y * w + x
                guard (pixels[i] >= 128) == inside else { continue }
                var v: Int32 =
                    border
                        && (x == 0 || y == 0 || x == w - 1 || y == height - 1)
                    ? 3 : 1_000_000
                if x > 0 { v = min(v, d[i - 1] + 3) }
                if y > 0 {
                    v = min(v, d[i - w] + 3)
                    if x > 0 { v = min(v, d[i - w - 1] + 4) }
                    if x + 1 < w { v = min(v, d[i - w + 1] + 4) }
                }
                d[i] = v
            }
        }
        for y in (0..<height).reversed() {
            try Task.checkCancellation()
            for x in (0..<w).reversed() {
                let i = y * w + x
                var v = d[i]
                if v == 0 { continue }
                if x + 1 < w { v = min(v, d[i + 1] + 3) }
                if y + 1 < height {
                    v = min(v, d[i + w] + 3)
                    if x > 0 { v = min(v, d[i + w - 1] + 4) }
                    if x + 1 < w { v = min(v, d[i + w + 1] + 4) }
                }
                d[i] = v
            }
        }
        return d
    }

    mutating func adjust(by amount: Int, feather: Double) throws {
        if amount != 0 {
            let d = try distances(inside: amount < 0, border: amount < 0)
            for i in pixels.indices where d[i] <= abs(amount) * 3 {
                pixels[i] = amount > 0 ? 255 : 0
            }
        }
        if feather > 0 {
            let d = try distances(inside: true)
            for i in pixels.indices where pixels[i] > 0 {
                pixels[i] = UInt8(
                    Double(pixels[i]) * min(1, Double(d[i]) / (3 * feather + 3))
                )
            }
        }
    }

    // Repair narrow transparent seams enclosed by the selected opaque color.
    // Require support on both sides so the outer silhouette cannot grow.
    mutating func closeInteriorSeams(_ rgba: [UInt8]) throws {
        for y in 0..<height {
            try Task.checkCancellation()
            for x in 0..<width {
                let i = y * width + x
                guard pixels[i] == 0, rgba[i * 4 + 3] < 255 else { continue }
                let across =
                    x > 0 && x + 1 < width
                    && pixels[i - 1] == 255 && pixels[i + 1] == 255
                let down =
                    y > 0 && y + 1 < height
                    && pixels[i - width] == 255 && pixels[i + width] == 255
                if across || down { pixels[i] = 254 }
            }
        }
        for i in pixels.indices where pixels[i] == 254 { pixels[i] = 255 }
    }

    // Extend beneath ink, never into unselected transparent background.
    // Mark each pass separately so a scan cannot propagate across a line.
    mutating func coverInkEdge(_ rgba: [UInt8]) throws {
        guard rgba.count == pixels.count * 4 else { throw MaskError.allocation }
        for pass in 0..<2 {
            let marker = UInt8(254 - pass)
            for y in 0..<height {
                try Task.checkCancellation()
                for x in 0..<width {
                    let i = y * width + x
                    guard pixels[i] == 0, rgba[i * 4 + 3] > 0 else { continue }
                    if (x > 0 && pixels[i - 1] > marker)
                        || (x + 1 < width && pixels[i + 1] > marker)
                        || (y > 0 && pixels[i - width] > marker)
                        || (y + 1 < height && pixels[i + width] > marker)
                    {
                        pixels[i] = marker
                    }
                }
            }
        }
        for i in pixels.indices where pixels[i] >= 253 { pixels[i] = 255 }
    }

    // Only soften stair steps, never straight edges or the outside of the canvas.
    mutating func smoothBoundary() throws {
        for y in 0..<height {
            try Task.checkCancellation()
            for x in 0..<width {
                let i = y * width + x
                guard pixels[i] > 0 else { continue }
                let horizontal =
                    (x > 0 && pixels[i - 1] == 0)
                    || (x + 1 < width && pixels[i + 1] == 0)
                guard horizontal else { continue }
                if (y > 0 && pixels[i - width] == 0)
                    || (y + 1 < height && pixels[i + width] == 0)
                {
                    pixels[i] = UInt8(max(1, Int(pixels[i]) * 3 / 4))
                }
            }
        }
    }

    static func bayer(_ x: Int, _ y: Int, size: Int) -> Double {
        var index = 0
        var bit = 1
        while bit < size {
            index =
                index * 4 + ((x ^ y) & bit == 0 ? 0 : 2)
                + (y & bit == 0 ? 0 : 1)
            bit *= 2
        }
        return (Double(index) + 0.5) / Double(size * size)
    }
}
