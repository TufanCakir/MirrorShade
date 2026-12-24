//
//  Models.swift
//  Mirror Shade
//
//  Created by Tufan Cakir on 11.11.26.
//

import SwiftData
import SwiftUI
import UIKit

// MARK: - Mirror Shade: Modelle

nonisolated enum CanvasSide: String, CaseIterable, Identifiable, Codable {
    case front = "Vorderseite"
    case back = "Rückseite"
    var id: String { rawValue }
    var other: CanvasSide { self == .front ? .back : .front }
    var fileSuffix: String { self == .front ? "front" : "back" }
}

nonisolated enum LayerKind: String, CaseIterable, Identifiable, Codable {
    case sketch = "Skizze"
    case base = "Basis"
    case shade = "Schatten"
    case highlight = "Licht"
    var id: String { rawValue }

    var blendMode: GraphicsContext.BlendMode {
        switch self {
        case .shade: return .multiply
        case .highlight: return .screen
        default: return .normal
        }
    }
    var cgBlendMode: CGBlendMode {
        switch self {
        case .shade: return .multiply
        case .highlight: return .screen
        default: return .normal
        }
    }
}

nonisolated enum BrushKind: String, CaseIterable, Identifiable, Codable {
    case ink = "Ink"
    case marker = "Marker"
    case pencil = "Bleistift"
    case airbrush = "Airbrush"
    case celShade = "Cel-Schatten"
    case rimLight = "Rim-Light"
    case fill = "Füllen"
    case eraser = "Radierer"
    var id: String { rawValue }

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

nonisolated struct RGBA: Codable, Equatable {
    var r: Double, g: Double, b: Double, a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    init(_ color: Color) {
        var rr: CGFloat = 0
        var gg: CGFloat = 0
        var bb: CGFloat = 0
        var aa: CGFloat = 1
        UIColor(color).getRed(&rr, green: &gg, blue: &bb, alpha: &aa)
        self.init(r: Double(rr), g: Double(gg), b: Double(bb), a: Double(aa))
    }

    var color: Color { Color(red: r, green: g, blue: b, opacity: a) }
    var uiColor: UIColor { UIColor(red: r, green: g, blue: b, alpha: a) }

    /// Cel-Shading-Schatten: dunkler + leicht kühler (Fake-3D-Look)
    var celShadow: RGBA {
        RGBA(r: r * 0.55, g: g * 0.52, b: min(1, b * 0.78 + 0.04), a: a)
    }
    /// Lichtfarbe: heller + leicht wärmer
    var celLight: RGBA {
        RGBA(
            r: min(1, r + (1 - r) * 0.55),
            g: min(1, g + (1 - g) * 0.45),
            b: min(1, b + (1 - b) * 0.30),
            a: a
        )
    }
}

/// Ein Strich. Punkte sind normalisiert (0...1), damit die Canvas-Größe
/// jederzeit geändert werden kann, ohne die Zeichnung zu verzerren.
nonisolated struct Stroke: Identifiable, Codable, Equatable {
    var id = UUID()
    var side: CanvasSide
    var layer: LayerKind
    var brush: BrushKind
    var color: RGBA
    var width: Double  // Anteil der Canvas-Breite (0...1)
    var opacity: Double
    var hardness: Double
    var points: [CGPoint]  // normalisiert 0...1
    var filled: Bool = false
    /// Apple-Pencil-Druck/Neigung als Breitenfaktor pro Punkt (1 = normal).
    /// Optional, damit alte Projekte weiter laden.
    var widthFactors: [Double]?
    var fillPNG: Data?
    var rasterOffset: CGSize?

    mutating func translate(by delta: CGSize) {
        if fillPNG != nil {
            let previous = rasterOffset ?? .zero
            rasterOffset = CGSize(width: previous.width + delta.width, height: previous.height + delta.height)
        } else {
            points = points.map { CGPoint(x: $0.x + delta.width, y: $0.y + delta.height) }
        }
    }
    var flipped: Bool?
    var evenOdd: Bool?
    var polygon: Bool?
    var pixelArt: Bool?
}

/// Position/Größe/Drehung des Referenzbilds relativ zur Canvas
nonisolated struct ReferenceTransform: Codable, Equatable {
    var offsetX: Double = 0  // Anteil der Canvas-Breite
    var offsetY: Double = 0  // Anteil der Canvas-Höhe
    var scale: Double = 1
    var rotation: Double = 0  // Grad
}

/// Ein Animations-Frame (enthält Vorder- und Rückseite)
nonisolated struct AnimationFrame: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var strokes: [Stroke] = []
    /// Zugehöriger Animation-Tag (z. B. Idle, Walk, Attack), nil = kein Tag
    var tagID: UUID?
}

/// Animation-Tag: gruppiert Frames zu einer Spiel-Animation (wie in Aseprite).
/// Frames tragen die Tag-ID, deshalb bleiben Tags beim Einfügen/Löschen von
/// Frames automatisch korrekt – kein Verschieben von Frame-Bereichen nötig.
nonisolated struct AnimationTag: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var colorHex: String
    var loop: Bool = true
    var pingPong: Bool = false
    /// Eigene FPS für diesen Tag, nil = globale FPS verwenden
    var fps: Double?

    var color: Color { Color(hex: colorHex) }

    static var defaults: [AnimationTag] {
        [
            AnimationTag(name: "Idle", colorHex: "#34C759", loop: true),
            AnimationTag(name: "Walk", colorHex: "#0A84FF", loop: true),
            AnimationTag(name: "Run", colorHex: "#FF9F0A", loop: true),
            AnimationTag(name: "Attack", colorHex: "#FF453A", loop: false),
            AnimationTag(name: "Jump", colorHex: "#BF5AF2", loop: false),
            AnimationTag(name: "Hurt", colorHex: "#FF375F", loop: false),
            AnimationTag(name: "Death", colorHex: "#8E8E93", loop: false),
        ]
    }
}

nonisolated extension Color {
    init(hex: String) {
        var value: UInt64 = 0
        let cleaned = hex.trimmingCharacters(
            in: CharacterSet(charactersIn: "#")
        )
        Scanner(string: cleaned).scanHexInt64(&value)
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    var hexString: String {
        let rgba = RGBA(self)
        return String(
            format: "#%02X%02X%02X",
            Int(rgba.r * 255),
            Int(rgba.g * 255),
            Int(rgba.b * 255)
        )
    }
}

/// Komplettes Projekt als Codable-Dokument (wird in SwiftData gespeichert)
nonisolated struct ProjectDocument: Codable {
    @concurrent
    func encodedForAutosave() async throws -> Data {
        try Task.checkCancellation()
        return try JSONEncoder().encode(self)
    }

    var name: String
    var canvasWidth: Int
    var canvasHeight: Int
    var whiteBackground: Bool
    var frames: [AnimationFrame]
    var currentFrameIndex: Int
    var fps: Double
    var referenceImageData: Data?
    var referenceOpacity: Double
    var referenceOverDrawing: Bool
    /// Optional, damit Projekte aus Version 2 weiterhin laden
    var tags: [AnimationTag]?
    var selectedTagID: UUID?
    var referenceTransform: ReferenceTransform?
    var lockedLayers: Set<LayerKind>?
}

// MARK: - SwiftData

@Model
final class DrawingProject {
    var id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
    var canvasWidth: Int
    var canvasHeight: Int
    var frameCount: Int
    /// ProjectDocument als JSON
    var documentData: Data

    init(
        name: String,
        canvasWidth: Int,
        canvasHeight: Int,
        frameCount: Int,
        documentData: Data
    ) {
        self.id = UUID()
        self.name = name
        self.createdAt = Date()
        self.updatedAt = Date()
        self.canvasWidth = canvasWidth
        self.canvasHeight = canvasHeight
        self.frameCount = frameCount
        self.documentData = documentData
    }
}
