import UIKit

nonisolated struct SpriteHitbox: Codable, Equatable, Identifiable {
    var id = UUID()
    let side: CanvasSide
    let rect: CGRect
    let role: String
}

nonisolated enum StudioMode: CaseIterable {
    case animation, skins, particles, rig, variants, shadow, tiles, hitboxes
}

nonisolated enum SpriteMotion: String, CaseIterable {
    case idle = "Idle"
    case walk = "Walk"
    case run = "Run"
    case jump = "Jump"
    case attack = "Attack"
}

nonisolated struct StudioOptions: Equatable {
    var mode = StudioMode.animation
    var skin = SkinStyle.inferno
    var rarity = Rarity.common
    var rig = SpriteRig(deformation: .weighted)
    var particle = ParticleStyle.fire
    var emitter = CGPoint(x: 0.5, y: 0.78)
    var motion = SpriteMotion.idle
    var count = 8
    var variants = 4
    var strength = 0.55
    var angle = 45.0
    var distance = 0.06
    var seam = 0.15
    var tileCount = 1
    var hue = 0.0
    var phase = 0.25
    var total: Int {
        switch mode {
        case .animation, .particles, .rig: count
        case .variants: variants
        case .tiles: tileCount
        default: 1
        }
    }
}

nonisolated struct GameStudioEngine {
    let engine: FillEngine
    let strokes: [Stroke]
    let options: StudioOptions
    var width: Int { engine.width }
    var height: Int { engine.height }

    @concurrent
    func render(preview: Bool) async throws -> [Data] {
        try Task.checkCancellation()
        var source = try engine.raster(strokes, layers: engine.visible)
        let bounds = try artworkBounds(source)
        guard
            !bounds.isNull || options.mode == .hitboxes
                || options.mode == .particles
        else {
            throw StudioError.empty
        }
        let count = preview && options.mode != .tiles ? 1 : options.total
        if options.mode == .tiles {
            try blendEdges(&source, horizontal: true)
            try blendEdges(&source, horizontal: false)
        }
        let mesh: SkinMesh?
        if options.mode == .rig, let mode = options.rig.deformation,
           mode != .rigid || !options.rig.hasBindings {
            mesh = try SkinMesh(rig: options.rig, width: width, height: height)
        } else {
            mesh = nil
        }
        var output: [Data] = []
        for n in 0..<count {
            try Task.checkCancellation()
            let phase = preview ? options.phase : Double(n) / Double(count)
            let data = try autoreleasepool {
                switch options.mode {
                case .skins:
                    var pixels = try skinPixels(source)
                    return try engine.encode(&pixels)
                case .particles:
                    var pixels = try particlePixels(source, phase: phase)
                    return try engine.encode(&pixels)
                case .rig:
                    if let mesh {
                        var pixels = try mesh.render(source, phase: phase)
                        return try engine.encode(&pixels)
                    }
                    if options.rig.hasBindings
                        && strokes.contains(where: {
                            $0.side == engine.side
                                && options.rig.bindings?.contains($0.layer)
                                    == true
                        })
                    {
                        return try renderParts(phase: phase)
                    }
                    var grid = WarpState(original: Data(), sourceIDs: [])
                    try rigPose(&grid, phase: phase)
                    if grid.offsets.allSatisfy({ $0 == .zero }) {
                        return try engine.encode(&source)
                    }
                    return try engine.warpImage(
                        source,
                        state: grid,
                        crisp: false
                    )
                case .animation:
                    var state = WarpState(original: Data(), sourceIDs: [])
                    try pose(&state, bounds: bounds, phase: phase)
                    if state.offsets.allSatisfy({ $0 == .zero }) {
                        return try engine.encode(&source)
                    }
                    return try engine.warpImage(
                        source,
                        state: state,
                        crisp: false
                    )
                case .tiles:
                    var tile = try tileVariant(source, index: n)
                    return try engine.encode(&tile)
                case .variants:
                    let offset =
                        preview ? 0 : Double(n) / Double(options.variants)
                    var pixels = try recolor(
                        source,
                        degrees: options.hue + 360 * offset
                    )
                    return try engine.encode(&pixels)
                case .shadow:
                    var pixels = try shadow(source)
                    return try engine.encode(&pixels)
                case .hitboxes:
                    return try engine.encode(&source)
                }
            }
            output.append(data)
        }
        return output
    }

    enum StudioError: Error { case empty }

    func artworkBounds(_ pixels: [UInt8]) throws -> CGRect {
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        for y in 0..<height {
            try Task.checkCancellation()
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 0 {
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= minX else { return .null }
        return CGRect(
            x: minX,
            y: minY,
            width: maxX - minX + 1,
            height: maxY - minY + 1
        )
    }

    // Inverse mapping around the visible silhouette, with the feet as the pivot.
    private func pose(_ state: inout WarpState, bounds: CGRect, phase: Double)
        throws
    {
        let w = Double(width)
        let h = Double(height)
        let t = phase * 2 * Double.pi
        let cycle = sin(t)
        let pulse = (1 - cos(t)) / 2
        let power = options.strength
        for i in state.offsets.indices {
            if i % WarpState.stride == 0 { try Task.checkCancellation() }
            let p = WarpState.point(i)
            let x = (p.x * w - bounds.midX) / bounds.width
            let y = (bounds.maxY - p.y * h) / bounds.height
            let upper = min(1, max(0, y))
            var u = 0.0
            var v = 0.0
            switch options.motion {
            case .idle:
                u = -x * pulse * 0.065 * upper
                v = -y * pulse * 0.065
            case .walk, .run:
                let speed = options.motion == .run ? 1.65 : 1
                let feet = max(0, 1 - upper * 2.4)
                u =
                    -speed
                    * (cycle * (0.055 * upper + 0.13 * feet) + (speed - 1)
                        * 0.16 * upper)
                v =
                    speed
                    * (abs(cycle) * 0.06 + feet * cycle * tanh(x * 12) * 0.085)
            case .jump:
                let lift = max(0, (pulse - 0.25) / 0.75)
                let crouch = pow(sin(t), 4)
                u = -x * crouch * 0.2
                v = lift * 0.29 - y * crouch * 0.24
            case .attack:
                let strike = pow(pulse, 4)
                u = -(strike * 0.28 - cycle * 0.075) * upper
                v = -y * strike * 0.1
            }
            state.offsets[i] = SIMD2(
                Float(u * power * bounds.width / w),
                Float(v * power * bounds.height / h)
            )
        }
    }

    // Pair opposite borders in premultiplied RGBA. The outermost pixels match exactly.
    private func blendEdges(_ pixels: inout [UInt8], horizontal: Bool) throws {
        let length = horizontal ? width : height
        let lines = horizontal ? height : width
        let band = max(1, min(length / 2, Int(Double(length) * options.seam)))
        for line in 0..<lines {
            try Task.checkCancellation()
            for n in 0..<band {
                let t = 1 - Double(n) / Double(band)
                let weight = t * t * (3 - 2 * t) / 2
                let a = (horizontal ? line * width + n : n * width + line) * 4
                let b =
                    (horizontal
                        ? line * width + length - 1 - n
                        : (length - 1 - n) * width + line) * 4
                for c in 0..<4 {
                    let left = Double(pixels[a + c])
                    let right = Double(pixels[b + c])
                    pixels[a + c] = UInt8(
                        (left + (right - left) * weight).rounded()
                    )
                    pixels[b + c] = UInt8(
                        (right + (left - right) * weight).rounded()
                    )
                }
            }
        }
    }

    // Each variant samples a different interior but shares the same border texels.
    private func tileVariant(_ source: [UInt8], index: Int) throws -> [UInt8] {
        guard index > 0 else { return source }
        var result = source
        let band = max(1, Double(min(width, height)) * options.seam)
        let shiftX = width * (index % 3) / 3
        let shiftY = height * (index / 3) / 3
        for y in 0..<height {
            try Task.checkCancellation()
            for x in 0..<width {
                let edge = min(x, width - x - 1, y, height - y - 1)
                let t = min(1, Double(edge) / band)
                let weight = t * t * (3 - 2 * t)
                let i = (y * width + x) * 4
                let j =
                    (((y + shiftY) % height) * width + (x + shiftX) % width) * 4
                for c in 0..<4 {
                    let a = Double(source[i + c])
                    let b = Double(source[j + c])
                    result[i + c] = UInt8((a + (b - a) * weight).rounded())
                }
            }
        }
        return result
    }

    private func shadow(_ source: [UInt8]) throws -> [UInt8] {
        var output = source
        let angle = options.angle * .pi / 180
        let distance = Double(min(width, height)) * options.distance
        let dx = Int((cos(angle) * distance).rounded())
        let dy = Int((sin(angle) * distance).rounded())
        for y in 0..<height {
            try Task.checkCancellation()
            guard (0..<height).contains(y + dy) else { continue }
            for x in 0..<width where (0..<width).contains(x + dx) {
                let i = (y * width + x) * 4 + 3
                let j = ((y + dy) * width + x + dx) * 4 + 3
                let alpha = Double(source[j]) * options.strength
                output[i] = UInt8(
                    (Double(source[i]) + alpha * (1 - Double(source[i]) / 255))
                        .rounded()
                )
            }
        }
        return output
    }

    private func recolor(_ source: [UInt8], degrees: Double) throws -> [UInt8] {
        var output = source
        let angle = degrees * .pi / 180
        let c = cos(angle)
        let s = sin(angle) / sqrt(3.0)
        let a = (1 - c) / 3
        for y in 0..<height {
            try Task.checkCancellation()
            for x in 0..<width {
                let j = (y * width + x) * 4
                let alpha = Int(source[j + 3])
                guard alpha > 0 else { continue }
                let r = Double(source[j])
                let g = Double(source[j + 1])
                let b = Double(source[j + 2])
                let gray = (r + g + b) * a
                func channel(_ v: Double) -> UInt8 {
                    UInt8(max(0, min(alpha, Int(v.rounded()))))
                }
                output[j] = channel(gray + c * r + s * (b - g))
                output[j + 1] = channel(gray + c * g + s * (r - b))
                output[j + 2] = channel(gray + c * b + s * (g - r))
            }
        }
        return output
    }
}
