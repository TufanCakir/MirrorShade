import SwiftUI

nonisolated extension BrushKind {
    var icon: String {
        switch self {
        case .shape: return "square.on.circle"
        case .fire: return "flame.fill"
        case .ice: return "snowflake"
        case .smoke: return "smoke.fill"
        case .magic: return "sparkles"
        case .grass: return "leaf.fill"
        case .stone: return "mountain.2.fill"
        case .lava: return "volcano.fill"
        case .fur: return "pawprint.fill"
        case .slime: return "drop.fill"
        case .lightning: return "bolt.fill"
        case .pixel: return "square.grid.3x3.fill"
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
