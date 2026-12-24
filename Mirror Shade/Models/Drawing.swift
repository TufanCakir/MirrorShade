import Foundation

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
}

nonisolated struct RGBA: Codable, Equatable {
    var r: Double, g: Double, b: Double, a: Double

    init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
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
    var points: [CGPoint]
    var filled: Bool = false
    /// Apple-Pencil-Druck/Neigung als Breitenfaktor pro Punkt (1 = normal).
    /// Optional, damit alte Projekte weiter laden.
    var widthFactors: [Double]?
    var fillPNG: Data?
    var rasterOffset: CGSize?
    var flipped: Bool?
    var evenOdd: Bool?
    var polygon: Bool?
    var pixelArt: Bool?
}

nonisolated struct ReferenceTransform: Codable, Equatable {
    var offsetX: Double = 0  // Anteil der Canvas-Breite
    var offsetY: Double = 0  // Anteil der Canvas-Höhe
    var scale: Double = 1
    var rotation: Double = 0  // Grad
}
