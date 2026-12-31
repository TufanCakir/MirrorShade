import Observation
import RealityKit
import UIKit

@available(iOS 18.0, *)
@MainActor @Observable
final class GameViewModel {
    let root = Entity()
    private let player = Entity()
    private let camera = PerspectiveCamera()
    private let sun = DirectionalLight()
    private let boxes = Entity()
    private var mesh: ModelEntity?
    private var rest: [Transform] = []
    private var clips: [String: [[SIMD4<Float>]]] = [:]
    @ObservationIgnored var game = GameModel()
    private var playback: AnimationPlaybackController?
    private(set) var playingClip = false
    private(set) var canAnimate = false
    var animationEnabled = false {
        didSet {
            if !animationEnabled { stopAnimation() }
        }
    }
    var overhead = false
    var night = false
    var hitboxes = false
    var coordinates = ""
    var ready = false
    var failed = false

    func load(_ folder: URL) async throws {
        let character = try await Entity(
            contentsOf: folder.appending(path: "Character.usdz")
        )
        let data = try Data(contentsOf: folder.appending(path: "Motions.json"))
        clips = try JSONDecoder().decode(
            [String: [[SIMD4<Float>]]].self,
            from: data
        )
        mesh = character.findEntity(named: "Drawing") as? ModelEntity
        rest = mesh?.jointTransforms ?? []
        canAnimate = !rest.isEmpty && !clips.isEmpty
        animationEnabled = false
        let bounds = character.visualBounds(relativeTo: nil)
        let scale = 1 / max(0.001, bounds.extents.y, bounds.extents.x)
        character.scale = SIMD3(repeating: scale)
        character.position =
            -SIMD3(bounds.center.x, bounds.min.y, bounds.center.z) * scale
        game.height = bounds.extents.y * scale
        game.radius = min(
            0.8,
            max(0.15, max(bounds.extents.x, bounds.extents.z) * scale / 2)
        )
        player.addChild(character)
        root.addChild(player)
        root.addChild(camera)
        root.addChild(sun)
        root.addChild(boxes)
        sun.look(at: .zero, from: [2, 4, 3], relativeTo: nil)
        func block(
            _ size: SIMD3<Float>,
            _ center: SIMD3<Float>,
            _ color: UIColor
        ) {
            let shape = MeshResource.generateBox(size: size)
            let node = ModelEntity(
                mesh: shape,
                materials: [SimpleMaterial(color: color, isMetallic: false)]
            )
            node.position = center
            root.addChild(node)
            let wire = outline(size)
            wire.position = center
            boxes.addChild(wire)
        }
        block(
            [10, 0.1, 10],
            [0, -0.05, 0],
            UIColor(red: 0.19, green: 0.24, blue: 0.32, alpha: 1)
        )
        for p in game.platforms { block(p.size, p.center, .systemIndigo) }
        let body = outline([2 * game.radius, game.height, 2 * game.radius])
        body.name = "Body"
        boxes.addChild(body)
        update(0)
        ready = true
    }

    private func outline(_ size: SIMD3<Float>) -> ModelEntity {
        var wire = UnlitMaterial(color: .systemMint)
        wire.triangleFillMode = .lines
        wire.readsDepth = false
        return ModelEntity(mesh: .generateBox(size: size), materials: [wire])
    }

    func toggleClip() {
        guard canAnimate else { return }
        if playingClip {
            animationEnabled = false
        } else if let mesh, let animation = mesh.availableAnimations.first {
            animationEnabled = true
            game.direction = .zero
            playback = mesh.playAnimation(animation.repeat())
            playingClip = true
        }
    }

    private func stopAnimation() {
        playback?.stop()
        playback = nil
        playingClip = false
        game.attackTime = 0
        if !rest.isEmpty { mesh?.jointTransforms = rest }
    }

    @ObservationIgnored private var lastTick: Date?

    func render(at time: Date) {
        var elapsed = Float(
            min(0.15, max(0, time.timeIntervalSince(lastTick ?? time)))
        )
        lastTick = time
        while elapsed > 0.033 {
            game.step(0.033)
            elapsed -= 0.033
        }
        update(elapsed)
    }

    func update(_ dt: Float) {
        game.step(dt)
        player.position = game.position
        player.orientation = simd_quatf(angle: game.yaw, axis: [0, 1, 0])
        if hitboxes {
            let text = String(
                format: "X %.2f   Y %.2f   Z %.2f",
                game.position.x,
                game.position.y,
                game.position.z
            )
            if text != coordinates {
                Task { @MainActor in self.coordinates = text }
            }
        }
        boxes.isEnabled = hitboxes
        boxes.findEntity(named: "Body")?.position =
            game.position + [0, game.height / 2, 0]
        sun.light.intensity = night ? 450 : 2700
        let target = game.position + SIMD3<Float>(0, 0.5, 0)
        let offset: SIMD3<Float> = overhead ? [0, 6, 0.2] : [0, 1.6, 3.1]
        camera.look(at: target, from: target + offset, relativeTo: root)
        guard animationEnabled, !playingClip else { return }
        let moving = simd_length(game.direction) > 0.05
        let action =
            game.attackTime > 0
            ? "attack" : !game.grounded ? "jump" : moving ? "move" : "idle"
        let phase =
            action == "attack"
            ? 1 - game.attackTime / 0.5
            : action == "jump"
                ? min(1, max(0, (4.7 - game.velocity) / 9.4))
                : (game.clock * (moving ? 1.6 : 0.7)).truncatingRemainder(
                    dividingBy: 1
                )
        guard let mesh, let frames = clips[action], !frames.isEmpty else {
            return
        }
        let pose = frames[
            min(frames.count - 1, Int(max(0, phase) * Float(frames.count - 1)))
        ]
        guard pose.count == rest.count else { return }
        var joints = rest
        for i in joints.indices {
            joints[i].rotation = simd_quatf(vector: pose[i])
        }
        mesh.jointTransforms = joints
    }
}
