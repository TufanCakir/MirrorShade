//
//  FillSettings.swift
//  Mirror Shade
//
//  Created by Tufan Cakir on 24.12.26.
//

import Foundation

nonisolated enum FillMode: String, Codable, CaseIterable {
    case lasso = "Lasso"
    case bucket = "Flood fill"
    case polygon = "Polygon"
    case gradient = "Gradient"
    case pattern = "Pattern"
    case dither = "Dither"
    case contour = "Contour"
    case erase = "Erase area"
    case mirror = "Mirror fill"
    case cel = "Cel shading"
    case rim = "Rim light"
    case replace = "Replace colors"

    var symbol: String {
        switch self {
        case .lasso: "lasso"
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

    var path: Bool { [.lasso, .polygon, .erase, .mirror].contains(self) }
    var lighting: Bool { self == .cel || self == .rim }
    var samples: Bool { !path && !lighting && self != .replace }
}

nonisolated enum FrameScope: String, CaseIterable, Codable {
    case current = "Current frame"
    case selected = "Selected frames"
    case all = "All frames"
    case category = "Animation category"
}

nonisolated struct FillSettings: Codable, Equatable {
    var mode = FillMode.lasso
    var tolerance = 0.0
    var opacity = 1.0
    var gap = 0.0
    var expand = 0.0
    var feather = 0.0
    // Older documents shared these values across tools. The bucket starts with a hard, full-size edge.
    var bucketExpansion: Double?
    var bucketFeather: Double?

    var edgeExpansion: Double {
        get { mode == .bucket ? bucketExpansion ?? 0 : expand }
        set {
            if mode == .bucket { bucketExpansion = newValue } else { expand = newValue }
        }
    }

    var edgeFeather: Double {
        get { mode == .bucket ? bucketFeather ?? 0 : feather }
        set {
            if mode == .bucket { bucketFeather = newValue } else { feather = newValue }
        }
    }

    var softBucket: Bool {
        get { (bucketFeather ?? 0) > 0 }
        set { bucketFeather = newValue ? 2 : 0 }
    }
    var smooth = true
    var contiguous = true
    var visible = false
    var lock = false
    var pixel = false
    var live = true
    var evenOdd = false
    var vertical = false
    var gradient = 0
    var pattern = 0
    var scale = 12.0
    var spacing = 6.0
    var angle = 0.0
    var matrix = 4
    var mix = 0.5
    var width = 12.0
    var levels = 3.0
    var second = RGBA(r: 1, g: 1, b: 1)
    var middle = RGBA(r: 0.5, g: 0.5, b: 0.5)
    var midpoint = 0.5
    var threeStops = false
    var startAlpha = 1.0
    var scope = FrameScope.current

    var crisp: Bool { pixel || mode == .dither }
    var alphaLock: Bool { lock && mode != .erase }
    var vector: Bool {
        (mode == .lasso || mode == .polygon) && !alphaLock && !pixel && smooth
            && expand == 0 && feather == 0
    }
}
