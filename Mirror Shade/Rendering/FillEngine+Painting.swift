import UIKit

nonisolated extension RGBA {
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

nonisolated extension FillEngine {
    func paint(_ mask: FillMask, into output: inout [UInt8]) throws -> Bool {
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
        return changed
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
