import UIKit

nonisolated enum WarpTool: String, Codable, CaseIterable {
    case push, bloat, pinch, twirl, wave, stretch, squash, ripple
    case smooth, reconstruct, freeze, thaw, puppet, mesh
}

nonisolated struct WarpGuides: Equatable {
    var frozen = Set<Int>()
    var pins: [CGPoint] = []
}

// Normalized inverse displacements let preview, export and tweens share one grid.
nonisolated struct WarpState: Codable, Equatable {
    static let divisions = 128
    static let stride = divisions + 1
    static let count = stride * stride
    let original: Data
    let sourceIDs: [UUID]
    var offsets = [SIMD2<Float>](repeating: .zero, count: count)

    static func point(_ i: Int) -> CGPoint {
        CGPoint(
            x: Double(i % stride) / Double(divisions),
            y: Double(i / stride) / Double(divisions)
        )
    }

    func offset(_ x: Float, _ y: Float) -> SIMD2<Float> {
        let u = min(1, max(0, x)) * Float(Self.divisions)
        let v = min(1, max(0, y)) * Float(Self.divisions)
        let col = min(Int(u), Self.divisions - 1)
        let row = min(Int(v), Self.divisions - 1)
        let i = row * Self.stride + col
        let j = i + Self.stride
        let a = offsets[i] + (offsets[i + 1] - offsets[i]) * (u - Float(col))
        let b = offsets[j] + (offsets[j + 1] - offsets[j]) * (u - Float(col))
        return a + (b - a) * (v - Float(row))
    }
}

nonisolated extension FillEngine {
    func warped(
        _ strokes: [Stroke],
        stroke: Stroke,
        start: CGPoint,
        end: CGPoint
    ) throws -> [Stroke] {
        let active = strokes.filter {
            $0.appears(on: side, using: layerSides) && $0.layer == layer
        }
        var state: WarpState
        var source: [UInt8]
        if active.count == 1, var base = active.first, let saved = base.warp,
            saved.offsets.count == WarpState.count, base.rasterOffset == nil,
            base.flipped != true,
            base.opacity == 1
        {
            state = saved
            base.fillPNG = saved.original
            source = try raster([base], layers: [layer])
        } else {
            if settings.warpTool == .reconstruct || settings.warpTool == .smooth
            {
                return strokes
            }
            source = try raster(active, layers: [layer])
            state = WarpState(
                original: try encode(&source),
                sourceIDs: active.map(\.id)
            )
        }
        let old = state.offsets
        try deform(&state, start: start, end: end)
        guard old != state.offsets else { return strokes }
        var result = stroke
        result.opacity = 1
        result.points = []
        result.pixelArt = settings.crisp
        result.warp = state
        result.fillPNG = try warpImage(
            source,
            state: state,
            crisp: settings.crisp
        )
        if active.count == 1 && active.first?.fillPNG == result.fillPNG {
            return strokes
        }
        return strokes.filter {
            !$0.appears(on: side, using: layerSides) || $0.layer != layer
        } + [
            result
        ]
    }

    private func deform(_ state: inout WarpState, start: CGPoint, end: CGPoint)
        throws
    {
        let tool = settings.warpTool ?? .push
        let strength = settings.warpStrength ?? 0.75
        let w = Double(width)
        let h = Double(height)
        let dx = (end.x - start.x) * w
        let dy = (end.y - start.y) * h
        let length = hypot(dx, dy)
        guard length > 0, strength > 0 else { return }
        let radius = max(1, min(w, h) * (settings.warpSize ?? 0.5) / 2)
        let amount = strength * min(1, length / (radius * 0.5))
        let push = tool == .push || tool == .puppet
        let scale = strength * min(1, radius * 0.55 / length)
        let cx = start.x * w + (push ? dx * scale : 0)
        let cy = start.y * h + (push ? dy * scale : 0)
        let before = state
        for i in state.offsets.indices {
            if i % WarpState.stride == 0 { try Task.checkCancellation() }
            if guides.frozen.contains(i) { continue }
            let p = WarpState.point(i)
            let reflect =
                mirrored
                && (settings.vertical
                    ? (p.y - 0.5) * (start.y - 0.5) < 0
                    : (p.x - 0.5) * (start.x - 0.5) < 0)
            let flipX = reflect && !settings.vertical
            let flipY = reflect && settings.vertical
            let x = (flipX ? 1 - p.x : p.x) * w - cx
            let y = (flipY ? 1 - p.y : p.y) * h - cy
            let t = hypot(x, y) / radius
            guard t < 1 || tool == .mesh else { continue }
            let falloff = (1 - t) * (1 - t) * (1 + 2 * t)
            let a = amount * falloff
            var u = 0.0
            var v = 0.0
            switch tool {
            case .push, .puppet:
                var weight = scale * falloff
                if tool == .puppet {
                    for pin in guides.pins {
                        let distance = hypot(
                            (p.x - pin.x) * w,
                            (p.y - pin.y) * h
                        )
                        weight *= min(1, distance / (radius * 0.3))
                    }
                }
                u = -dx * weight
                v = -dy * weight
            case .bloat, .pinch:
                let factor = (tool == .bloat ? -0.75 : 0.75) * a
                u = x * factor
                v = y * factor
            case .twirl:
                let angle = (dx < 0 ? 1.0 : -1.0) * Double.pi * a
                u = x * (cos(angle) - 1) - y * sin(angle)
                v = x * sin(angle) + y * (cos(angle) - 1)
            case .wave:
                u = sin(y / radius * 3 * .pi) * a * radius * 0.16
            case .stretch:
                let projection = (x * dx + y * dy) / length
                u = -0.8 * a * projection * dx / length
                v = -0.8 * a * projection * dy / length
            case .squash:
                u = -x * a * 0.55
                v = y * a * 0.8
            case .ripple:
                let factor = sin(t * 4 * .pi) * a * 0.25
                u = x * factor
                v = y * factor
            case .mesh:
                let weight =
                    max(0, 1 - abs(x) * 4 / w) * max(0, 1 - abs(y) * 4 / h)
                guard weight > 0 else { continue }
                u = -dx * weight * strength
                v = -dy * weight * strength
            case .smooth, .reconstruct:
                var target = SIMD2<Float>.zero
                if tool == .smooth {
                    let step: Float = 2 / Float(WarpState.divisions)
                    let px = Float(p.x)
                    let py = Float(p.y)
                    target =
                        (before.offset(px - step, py)
                            + before.offset(px + step, py)
                            + before.offset(px, py - step)
                            + before.offset(px, py + step)) / 4
                }
                state.offsets[i] += (target - before.offsets[i]) * Float(a)
                continue
            case .freeze, .thaw: continue
            }
            let delta = SIMD2<Float>(
                Float((flipX ? -u : u) / w),
                Float((flipY ? -v : v) / h)
            )
            state.offsets[i] =
                delta
                + before.offset(Float(p.x) + delta.x, Float(p.y) + delta.y)
        }
    }

    func warpImage(_ source: [UInt8], state: WarpState, crisp: Bool) throws
        -> Data
    {
        var pixels = source
        let w = Float(width)
        let h = Float(height)
        // Only visit tiles touched by a displaced grid vertex. Include the
        // neighbouring cell because interpolation also affects its interior.
        var left = WarpState.divisions
        var right = 0
        var topRow = WarpState.divisions
        var bottomRow = 0
        for i in state.offsets.indices where state.offsets[i] != .zero {
            let col = i % WarpState.stride
            let row = i / WarpState.stride
            left = min(left, col)
            right = max(right, col)
            topRow = min(topRow, row)
            bottomRow = max(bottomRow, row)
        }
        guard left <= right else { return state.original }
        let xMin = max(0, (left - 1) * width / WarpState.divisions)
        let xMax = min(width, (right + 1) * width / WarpState.divisions + 1)
        let yMin = max(0, (topRow - 1) * height / WarpState.divisions)
        let yMax = min(
            height,
            (bottomRow + 1) * height / WarpState.divisions + 1
        )
        for y in yMin..<yMax {
            try Task.checkCancellation()
            for x in xMin..<xMax {
                let delta = state.offset(
                    (Float(x) + 0.5) / w,
                    (Float(y) + 0.5) / h
                )
                if delta == .zero { continue }
                let sx = Float(x) + delta.x * w
                let sy = Float(y) + delta.y * h
                let dest = (y * width + x) * 4
                guard sx > -1, sy > -1, sx < w, sy < h else {
                    for c in 0..<4 { pixels[dest + c] = 0 }
                    continue
                }
                let ix = Int(crisp ? sx.rounded() : floor(sx))
                let iy = Int(crisp ? sy.rounded() : floor(sy))
                let fx = crisp ? 0 : sx - Float(ix)
                let fy = crisp ? 0 : sy - Float(iy)
                for c in 0..<4 {
                    func sample(_ col: Int, _ row: Int) -> Float {
                        guard col >= 0, row >= 0, col < width, row < height
                        else { return 0 }
                        return Float(source[(row * width + col) * 4 + c])
                    }
                    let top =
                        sample(ix, iy) * (1 - fx) + sample(ix + 1, iy) * fx
                    let bottom =
                        sample(ix, iy + 1) * (1 - fx) + sample(ix + 1, iy + 1)
                        * fx
                    pixels[dest + c] = UInt8(
                        clamping: Int((top * (1 - fy) + bottom * fy).rounded())
                    )
                }
            }
        }
        return try encode(&pixels)
    }
}
