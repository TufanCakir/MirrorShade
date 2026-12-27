import Foundation

nonisolated struct AnimationFrame: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var strokes: [Stroke] = []

    var tagID: UUID?
    var hitboxes: [SpriteHitbox]?
    var skin: SkinInfo?
    var skeleton: SpriteRig?
}

nonisolated struct AnimationTag: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var colorHex: String
    var loop: Bool = true
    var pingPong: Bool = false
    /// Eigene FPS für diesen Tag, nil = globale FPS verwenden
    var fps: Double?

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
