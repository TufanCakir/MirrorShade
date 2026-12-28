import SwiftUI

nonisolated extension BrushKind {
    var icon: String {
        switch self {
        case .shape: return "square.on.circle"
        case .drip: return "drop"
        case .web: return "network"
        case .plasma: return "bolt.circle"
        case .crystal: return "diamond"
        case .galaxy: return "moon.stars"
        case .bubble: return "bubbles.and.sparkles"
        case .vine: return "leaf"
        case .cable: return "cable.connector"
        case .explosion: return "burst"
        case .specter: return "eye"
        case .alien: return "cross.case"
        case .metal: return "cylinder"
        case .mushroom: return "tree"
        case .stardust: return "sparkles"
        case .brick: return "rectangle.grid.3x2"
        case .fire: return "flame.fill"
        case .ice: return "snowflake"
        case .smoke: return "smoke.fill"
        case .magic: return "sparkles"
        case .grass: return "leaf.fill"
        case .stone: return "mountain.2.fill"
        case .lava: return "flame.circle.fill"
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
