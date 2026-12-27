import CoreGraphics
import Foundation

nonisolated enum DrawingSymmetry: Equatable {
    case vertical, horizontal, both
    case radial(Int)

    var transforms: [CGAffineTransform] {
        let vertical = CGAffineTransform(scaleX: -1, y: 1)
        let horizontal = CGAffineTransform(scaleX: 1, y: -1)
        switch self {
        case .vertical: return [vertical]
        case .horizontal: return [horizontal]
        case .both:
            return [vertical, horizontal, CGAffineTransform(scaleX: -1, y: -1)]
        case .radial(let count):
            return (1..<count).map {
                CGAffineTransform(
                    rotationAngle: 2 * .pi * CGFloat($0) / CGFloat(count)
                )
            }
        }
    }

    func map(_ point: CGPoint, by transform: CGAffineTransform, size: CGSize)
        -> CGPoint
    {
        let local = CGPoint(
            x: (point.x - 0.5) * size.width,
            y: (point.y - 0.5) * size.height
        )
        let result = local.applying(transform)
        return CGPoint(
            x: result.x / size.width + 0.5,
            y: result.y / size.height + 0.5
        )
    }

    func copies(of stroke: Stroke, size: CGSize) -> [Stroke] {
        var copies: [Stroke] = []
        for transform in transforms {
            var copy = stroke
            copy.id = UUID()
            copy.points = stroke.points.map {
                map($0, by: transform, size: size)
            }
            if stroke.brush.isGameTool {
                copy.toolOrientation = transform
            } else if copy.points == stroke.points
                || copies.contains(where: { $0.points == copy.points })
            {
                continue
            }
            copies.append(copy)
        }
        return copies
    }
}
