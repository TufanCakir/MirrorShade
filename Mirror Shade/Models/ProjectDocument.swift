import Foundation

nonisolated struct ProjectDocument: Codable {
    var playground: PlaygroundLayout?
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
    var layerSides: LayerSides?
    var lockedLayers: Set<LayerKind>?
    var activeSide: CanvasSide?
    var referenceVisible: Bool?
    var includeReferenceInExport: Bool?
}
