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

    // Mark runs before enqueueing their neighbours. No recursion, even on a full canvas.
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
        var pending = [seed]
        while let point = pending.popLast() {
            try Task.checkCancellation()
            guard pixels[point] == 255 else { continue }
            var left = point
            while left % width != 0 && pixels[left - 1] == 255 { left -= 1 }
            var above = false
            var below = false
            let end = left - left % width + width
            while left < end && pixels[left] == 255 {
                pixels[left] = 1
                let up = left >= width && pixels[left - width] == 255
                let down =
                    left + width < pixels.count && pixels[left + width] == 255
                if up && !above { pending.append(left - width) }
                if down && !below { pending.append(left + width) }
                above = up
                below = down
                left += 1
            }
        }
        for i in pixels.indices { pixels[i] = pixels[i] == 1 ? 255 : 0 }
        if radius > 0 { try adjust(by: radius, feather: 0) }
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
