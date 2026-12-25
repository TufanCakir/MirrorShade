import SwiftUI

nonisolated extension BrushKind {
    var icon: String {
        switch self {
        case .ink: return "paintbrush.pointed.fill"
        case .marker: return "highlighter"
        case .pencil: return "pencil"
        case .airbrush: return "aqi.medium"
        case .celShade: return "moon.fill"
        case .rimLight: return "sun.max.fill"
        case .fill: return "paintbrush.fill"
        case .eraser: return "eraser.fill"
        }
    }
}

nonisolated extension AnimationTag {
    var color: Color { Color(hex: colorHex) }
}

nonisolated extension FillMode {
    var symbol: String {
        switch self {
        case .lasso: "lasso"
        case .reshape: "arrow.up.and.down.and.arrow.left.and.right"
        case .bucket: "paintbrush.fill"
        case .polygon: "pentagon"
        case .gradient: "circle.lefthalf.filled"
        case .pattern: "square.grid.3x3"
        case .dither: "checkerboard.rectangle"
        case .contour: "circle.circle"
        case .erase: "eraser.fill"
        case .mirror: "rectangle.split.2x1"
        case .cel: "moon.fill"
        case .rim: "sun.max.fill"
        case .replace: "film"
        }
    }
}
