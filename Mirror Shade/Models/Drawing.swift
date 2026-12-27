import Foundation

// Older documents used localized display names as serialized identifiers.
private nonisolated enum LegacyDrawingValues {
    static let names: [String: String] = {
        guard
            let url = Bundle.main.url(
                forResource: "LegacyDrawingValues",
                withExtension: "json"
            ),
            let data = try? Data(contentsOf: url),
            let names = try? JSONDecoder().decode(
                [String: String].self,
                from: data
            )
        else { return [:] }
        return names
    }()
}

nonisolated protocol DrawingIdentifier: RawRepresentable, Codable
where RawValue == String {}

nonisolated extension DrawingIdentifier {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let key = try container.decode(String.self)
        guard
            let value = Self(rawValue: key)
                ?? LegacyDrawingValues.names[key].flatMap(Self.init(rawValue:))
        else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown drawing identifier: \(key)"
            )
        }
        self = value
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

nonisolated enum CanvasSide: String, CaseIterable, Identifiable,
    DrawingIdentifier
{
    case front = "Front"
    case back = "Back"
    var id: String { rawValue }
    var other: CanvasSide { self == .front ? .back : .front }
    var fileSuffix: String { self == .front ? "front" : "back" }
}

nonisolated enum LayerKind: String, CaseIterable,
    Identifiable, DrawingIdentifier
{

    case image = "Image layer"
    case sketch = "Sketch"
    case base = "Base"
    case shade = "Shadow"
    case highlight = "Highlight"

    var id: String { rawValue }
}

nonisolated enum BrushKind: String, CaseIterable, Identifiable,
    DrawingIdentifier
{
    case shape = "Shapes"
    case drip = "Drips"
    case web = "Spiderweb"
    case plasma = "Plasma"
    case crystal = "Crystals"
    case galaxy = "Galaxy"
    case bubble = "Bubbles"
    case vine = "Vines"
    case cable = "Cables"
    case explosion = "Explosion"
    case specter = "Ghost pen"
    case alien = "Alien"
    case metal = "Metal"
    case mushroom = "Mushrooms"
    case stardust = "Stardust"
    case brick = "Brickwork"
    case fire = "Fire"
    case ice = "Ice"
    case smoke = "Smoke"
    case magic = "Magic"
    case grass = "Grass"
    case stone = "Stone"
    case lava = "Lava"
    case fur = "Fur"
    case slime = "Slime"
    case lightning = "Lightning"
    case pixel = "Pixel pen"
    case ink = "Ink"
    case marker = "Marker"
    case pencil = "Pencil"
    case airbrush = "Airbrush"
    case celShade = "Cel shading"
    case rimLight = "Rim light"
    case fill = "Fill"
    case eraser = "Eraser"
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
    var warp: WarpState?
    var rasterOffset: CGSize?
    var flipped: Bool?
    var evenOdd: Bool?
    var polygon: Bool?
    var pixelArt: Bool?
    var tileMap: Bool?
    var bucketUnderlay: Bool?
    var toolOrientation: CGAffineTransform?
    var shape: GameShape?
}

nonisolated struct ReferenceTransform: Codable, Equatable {
    var offsetX: Double = 0  // Anteil der Canvas-Breite
    var offsetY: Double = 0  // Anteil der Canvas-Höhe
    var scale: Double = 1
    var rotation: Double = 0  // Grad
}
