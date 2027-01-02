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
    case torso = "Torso"
    case leftThigh = "Left thigh"
    case leftShin = "Left shin"
    case rightThigh = "Right thigh"
    case rightShin = "Right shin"
    case leftArm = "Left upper arm"
    case leftForearm = "Left forearm"
    case leftHand = "Left hand"
    case rightArm = "Right upper arm"
    case rightForearm = "Right forearm"
    case rightHand = "Right hand"
    case head = "Head"
    case leftEye = "Left eye"
    case rightEye = "Right eye"
    case mouth = "Mouth"
    case custom1 = "Layer 1"
    case custom2 = "Layer 2"
    case custom3 = "Layer 3"
    case custom4 = "Layer 4"
    case custom5 = "Layer 5"
    case custom6 = "Layer 6"
    case custom7 = "Layer 7"
    case custom8 = "Layer 8"
    case custom9 = "Layer 9"
    case custom10 = "Layer 10"
    case custom11 = "Layer 11"
    case custom12 = "Layer 12"

    static let standard: [LayerKind] = [
        .image, .sketch, .base, .shade, .highlight,
    ]
    static let parts: [LayerKind] = [
        .torso, .leftThigh, .leftShin, .rightThigh, .rightShin, .leftArm,
        .leftForearm, .leftHand, .rightArm, .rightForearm, .rightHand, .head,
        .leftEye, .rightEye, .mouth,
    ]
    static var custom: [LayerKind] {
        allCases.filter { $0.rawValue.hasPrefix("Layer ") }
    }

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

nonisolated enum LayerSide: String, Codable {
    case original, both, front, back

    func includes(_ side: CanvasSide, original: CanvasSide) -> Bool {
        switch self {
        case .original: original == side
        case .both: true
        case .front: side == .front
        case .back: side == .back
        }
    }
}

typealias LayerSides = [LayerKind: LayerSide]

extension Stroke {
    nonisolated func appears(on target: CanvasSide, using sides: LayerSides)
        -> Bool
    {
        (sides[layer] ?? .original).includes(target, original: side)
    }
}
