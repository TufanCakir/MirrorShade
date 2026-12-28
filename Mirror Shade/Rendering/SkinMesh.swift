import Foundation
import CoreGraphics

nonisolated enum RigDeformation: String, Codable, CaseIterable {
    case rigid, weighted, elastic, curved, free
}

nonisolated extension SpriteRig {
    static var neutralCage: [CGPoint] {
        (0..<25).map { CGPoint(x: Double($0 % 5) / 4, y: Double($0 / 5) / 4) }
    }

    var controlPoints: [CGPoint] {
        if let cage, cage.count == 25 { return cage }
        return Self.neutralCage
    }
}

// Adjacent triangles share the same posed vertices. Bind once per clip, then
// interpolate source coordinates at destination pixel centers in each frame.
nonisolated struct SkinMesh {
    private struct Influence {
        let bone: Int
        let weight: CGFloat
        let along: CGFloat
    }

    let rig: SpriteRig
    let width: Int
    let height: Int
    private let columns: Int
    private let rows: Int
    private let rest: [CGPoint]
    private let vertices: [CGPoint]
    private let weights: [[Influence]]

    init(rig: SpriteRig, width: Int, height: Int) throws {
        self.rig = rig
        self.width = width
        self.height = height
        let points = rig.pixels(CGSize(width: width, height: height))
        rest = points
        let cols = rig.deformation == .free ? 4 : min(48, width)
        let lines = rig.deformation == .free ? 4 : min(48, height)
        columns = cols
        rows = lines
        let reach = max(1, CGFloat(min(width,height)) * rig.radius)
        var grid: [CGPoint] = []
        var bindings: [[Influence]] = []
        for y in 0...lines {
            try Task.checkCancellation()
            for x in 0...cols {
                let v = CGPoint(x: CGFloat(x * width) / CGFloat(cols), y: CGFloat(y * height) / CGFloat(lines))
                grid.append(v)
                var links: [Influence] = []
                if rig.deformation != .free {
                    for i in points.indices.dropFirst() {
                        let a = points[rig.parent(i)], b = points[i]
                        let d = SpriteRig.distanceSquared(v, a, b).squareRoot()
                        guard d < reach else { continue }
                        let dx = b.x - a.x, dy = b.y - a.y
                        let t = ((v.x - a.x)*dx + (v.y - a.y)*dy) / max(0.001, dx*dx + dy*dy)
                        let f = 1 - d / reach
                        links.append(Influence(bone: i, weight: f*f*(3-2*f), along: min(1,max(0,t))))
                    }
                }
                bindings.append(links)
            }
        }
        vertices = grid
        weights = bindings
    }

    private func posed(_ phase: Double) -> [CGPoint] {
        if rig.deformation == .free {
            let controls = rig.controlPoints
            let amount = sin(phase * 2 * .pi)
            return vertices.indices.map { i in
                let v = vertices[i]
                let x = v.x + (controls[i].x * CGFloat(width) - v.x) * amount
                let y = v.y + (controls[i].y * CGFloat(height) - v.y) * amount
                return CGPoint(x: x, y: y)
            }
        }
        let transforms = rig.pose(size: CGSize(width: width, height: height), phase: phase)
        let joints = rest.indices.map { rest[$0].applying(transforms[$0]) }
        return vertices.indices.map { i in
            let v = vertices[i]
            guard let closest = weights[i].max(by: { $0.weight < $1.weight }) else { return v }
            if rig.deformation == .rigid { return v.applying(transforms[closest.bone]) }
            var dx: CGFloat = 0, dy: CGFloat = 0, total: CGFloat = 0
            for link in weights[i] {
                let j = link.bone
                var q = v.applying(transforms[j])
                if rig.deformation == .curved {
                    // Quadratic bend with a tangent inherited from the preceding bone.
                    let parent = rig.parent(j)
                    let a = joints[parent], b = joints[j]
                    let prior = rest[j].applying(transforms[parent])
                    let t = link.along
                    let bend = t * (1 - t)
                    q.x += (prior.x - b.x) * bend
                    q.y += (prior.y - b.y) * bend
                    if parent == 0 {
                        let wave = sin(phase * 2 * .pi) * bend * 0.6
                        q.x -= (b.y - a.y) * wave
                        q.y += (b.x - a.x) * wave
                    }
                }
                let weight = link.weight * link.weight
                dx += (q.x - v.x) * weight
                dy += (q.y - v.y) * weight
                total += weight
            }
            let blend = min(1, closest.weight * 1.6) / max(0.000001, total)
            return CGPoint(x: v.x + dx * blend, y: v.y + dy * blend)
        }
    }

    func render(_ source: [UInt8], phase: Double) throws -> [UInt8] {
        if abs(sin(phase * 2 * .pi)) < 1e-10 && rig.deformation != .elastic { return source }
        let points = posed(phase)
        var output = [UInt8](repeating: 0, count: source.count)
        func triangle(_ i: Int, _ j: Int, _ k: Int) {
            let a = points[i], b = points[j], c = points[k]
            let bx = b.x-a.x, by = b.y-a.y, cx = c.x-a.x, cy = c.y-a.y
            let det = bx*cy - by*cx
            guard abs(det) > 0.000001 else { return }
            let x0 = max(0, Int(floor(min(a.x,b.x,c.x))))
            let x1 = min(width, Int(ceil(max(a.x,b.x,c.x))))
            let y0 = max(0, Int(floor(min(a.y,b.y,c.y))))
            let y1 = min(height, Int(ceil(max(a.y,b.y,c.y))))
            guard x1 > x0, y1 > y0 else { return }
            let p = vertices[i], q = vertices[j], r = vertices[k]
            for y in y0..<y1 {
                let dy = CGFloat(y) + 0.5 - a.y
                for x in x0..<x1 {
                    let dx = CGFloat(x) + 0.5 - a.x
                    let u = (dx*cy - dy*cx) / det
                    let v = (dy*bx - dx*by) / det
                    guard u >= -1e-7, v >= -1e-7, u+v <= 1.0000001 else { continue }
                    let sx = min(CGFloat(width-1), max(0, p.x + u*(q.x-p.x) + v*(r.x-p.x) - 0.5))
                    let sy = min(CGFloat(height-1), max(0, p.y + u*(q.y-p.y) + v*(r.y-p.y) - 0.5))
                    let ix = Int(sx), iy = Int(sy)
                    let fx = sx-CGFloat(ix), fy = sy-CGFloat(iy)
                    let top = (iy*width+ix)*4
                    let bottom = (min(height-1,iy+1)*width+ix)*4
                    let step = ix+1 < width ? 4 : 0
                    let dest = (y*width+x)*4
                    // Premultiplied RGBA prevents bright seams at translucent edges.
                    for channel in [3,0,1,2] {
                        let m = top + channel, n = bottom + channel
                        let first = CGFloat(source[m])*(1-fx) + CGFloat(source[m+step])*fx
                        let second = CGFloat(source[n])*(1-fx) + CGFloat(source[n+step])*fx
                        let value = UInt8(clamping: Int((first*(1-fy) + second*fy).rounded()))
                        if channel == 3 && value < output[dest+3] { break }
                        output[dest+channel] = value
                    }
                }
            }
        }
        for y in 0..<rows {
            try Task.checkCancellation()
            for x in 0..<columns {
                let a = y*(columns+1)+x, b = a+columns+1
                triangle(a,a+1,b+1)
                triangle(a,b+1,b)
            }
        }
        return output
    }
}