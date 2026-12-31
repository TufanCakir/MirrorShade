import Foundation
import simd

nonisolated enum StudioGameKit {
    static func prepare(model: URL, clip: StudioRig?, archive: Bool) throws
        -> URL
    {
        let folder = model.deletingLastPathComponent()
        let character = folder.appending(path: "Character.usdz")
        if character != model {
            try FileManager.default.moveItem(at: model, to: character)
        }
        var samples = [String: [[SIMD4<Float>]]]()
        if let clip {
            let rig = clip.rig
            let move: StudioRig.Motion =
                clip.motions.contains(.walk) ? .walk : .swim
            let actions: [String: StudioRig.Motion] = [
                "idle": .idle, "move": move, "attack": .attack, "jump": .jump,
            ]
            for (key, motion) in actions {
                var action = clip
                action.motion = motion
                samples[key] = (0...24).map { frame in
                    rig.joints.indices.map { index in
                        action.rotation(
                            index,
                            phase: Double(frame) / 24,
                            rig: rig
                        )
                        .vector
                    }
                }
            }
        }
        let data = try JSONEncoder().encode(samples)
        try data.write(to: folder.appending(path: "Motions.json"))
        guard archive else { return folder }
        let readme = """
            Mirror Shade • RealityKit game sample
            Create an iOS 18+ SwiftUI app. Add the three Swift files to the app target.
            Add Character.usdz and Motions.json to Copy Bundle Resources at the bundle root.
            Use GameView() as the content of WindowGroup in your app.
            Models without a skeleton remain static. Movement and jumping are always available.
            For rigged models, turn on Animation for gameplay or tap Play for the USDZ clip.
            Stop disables all animation and restores the rest pose.
            """
        let files =
            [
                ("Character.usdz", try Data(contentsOf: character)),
                ("Motions.json", data), ("README.txt", Data(readme.utf8)),
            ] + sources
        let output = folder.appending(path: "MirrorShade-RealityKit.zip")
        try DrawingUSDZ.package(files).write(to: output, options: .atomic)
        return output
    }

    // Standalone SwiftUI sources for the exported sample.
    private static let sources: [(String, Data)] = [
        (
            "GameModel.swift",
            Data(
                #"""
                import Foundation
                import simd

                nonisolated struct GameModel {
                    struct Platform {
                        let center: SIMD3<Float>
                        let size: SIMD3<Float>
                        var top: Float { center.y + size.y / 2 }
                    }

                    let platforms = [
                        Platform(center: [0, 0.18, -2], size: [2, 0.36, 1]),
                        Platform(center: [2, 0.35, -3.4], size: [1.8, 0.7, 1.5]),
                        Platform(center: [-2.4, 0.65, -1.5], size: [1.1, 1.3, 1.1]),
                    ]
                    var position = SIMD3<Float>.zero
                    var velocity: Float = 0
                    var direction = SIMD2<Float>.zero
                    var grounded = true
                    var yaw: Float = 0
                    var attackTime: Float = 0
                    var clock: Float = 0
                    var radius: Float = 0.32
                    var height: Float = 1

                    mutating func jump() {
                        guard grounded else { return }
                        velocity = 4.7
                        grounded = false
                    }

                    func overlaps(_ p: SIMD3<Float>, _ box: Platform) -> Bool {
                        abs(p.x - box.center.x) < box.size.x / 2 + radius
                            && abs(p.z - box.center.z) < box.size.z / 2 + radius
                    }

                    mutating func step(_ dt: Float) {
                        clock += dt
                        attackTime = max(0, attackTime - dt)
                        if simd_length(direction) > 0.05 {
                            yaw = atan2(direction.x, direction.y)
                        }
                        // Resolve horizontal axes separately to slide along walls.
                        for axis in [0, 2] {
                            var next = position
                            let limit = 5 - radius
                            next[axis] = min(
                                limit,
                                max(-limit, next[axis] + direction[axis / 2] * 2.4 * dt)
                            )
                            if !platforms.contains(where: {
                                overlaps(next, $0) && position.y < $0.top - 0.001
                            }) {
                                position = next
                            }
                        }
                        let floor =
                            platforms.filter { overlaps(position, $0) }.map(\.top).max() ?? 0
                        velocity -= 11 * dt
                        position.y += velocity * dt
                        grounded = position.y <= floor
                        if grounded {
                            velocity = 0
                            position.y = floor
                        }
                    }
                }
                """#.utf8
            )
        ),
        (
            "GameViewModel.swift",
            Data(
                #"""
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
                """#.utf8
            )
        ),
        (
            "GameView.swift",
            Data(
                #"""
                import RealityKit
                import SwiftUI

                @available(iOS 18.0, *)
                struct GameView: View {
                    var folder: URL? = Bundle.main.resourceURL
                    @Environment(\.dismiss) private var dismiss
                    @State private var model = GameViewModel()
                    @GestureState private var stick = CGSize.zero

                    var body: some View {
                        ZStack {
                            Color(red: 0.08, green: 0.09, blue: 0.16).ignoresSafeArea()
                            if model.ready {
                                TimelineView(.animation(minimumInterval: 1.0 / 30)) { tick in
                                    RealityView { content in
                                        content.camera = .virtual
                                        content.add(model.root)
                                    } update: { _ in
                                        model.render(at: tick.date)
                                    }
                                }
                                .ignoresSafeArea()
                            }
                            if model.failed {
                                Text("Could not load the game assets.")
                            } else if !model.ready {
                                ProgressView()
                            }
                            VStack {
                                HStack {
                                    Button("Done") { dismiss() }
                                    Spacer()
                                    Button(
                                        "USDZ animation",
                                        systemImage: model.playingClip
                                            ? "stop.fill" : "play.fill"
                                    ) {
                                        model.toggleClip()
                                    }.disabled(!model.ready || !model.canAnimate)
                                    Button("Camera", systemImage: "camera.rotate") {
                                        model.overhead.toggle()
                                    }
                                    Button(
                                        "Lighting",
                                        systemImage: model.night ? "moon" : "sun.max"
                                    ) { model.night.toggle() }
                                    Button("Hitboxes", systemImage: "view.3d") {
                                        model.hitboxes.toggle()
                                    }
                                    .tint(model.hitboxes ? .mint : .white)
                                }
                                .labelStyle(.iconOnly)
                                if model.ready {
                                    if model.canAnimate {
                                        Toggle("Animation", isOn: $model.animationEnabled)
                                            .toggleStyle(.switch)
                                            .fixedSize()
                                            .padding(.horizontal, 12)
                                            .background(.black.opacity(0.55), in: Capsule())
                                    } else {
                                        Text("No skeleton").font(.caption)
                                    }
                                }
                                if model.hitboxes {
                                    Text(verbatim: model.coordinates)
                                        .font(.caption.monospacedDigit())
                                        .padding(6)
                                        .background(.black.opacity(0.6), in: Capsule())
                                }
                                Spacer()
                                HStack {
                                    joystick
                                    Spacer()
                                    Button("Jump", systemImage: "arrow.up") {
                                        model.game.jump()
                                    }
                                    Button("Attack", systemImage: "bolt.fill") {
                                        model.game.attackTime = 0.5
                                    }.disabled(!model.animationEnabled)
                                }
                                .disabled(!model.ready || model.playingClip)
                            }
                            .buttonStyle(.bordered)
                            .padding()
                        }
                        .preferredColorScheme(.dark)
                        .task {
                            do {
                                guard let folder else { throw CocoaError(.fileNoSuchFile) }
                                if !model.ready { try await model.load(folder) }
                            } catch {
                                if !Task.isCancelled { model.failed = true }
                            }
                        }
                    }

                    private var joystick: some View {
                        Circle()
                            .fill(.white.opacity(0.15))
                            .frame(width: 96, height: 96)
                            .overlay(
                                Circle().fill(.white).frame(width: 32, height: 32).offset(stick)
                            )
                            .gesture(
                                DragGesture(minimumDistance: 0).updating($stick) {
                                    value,
                                    state,
                                    _ in
                                    let x = value.location.x - 48
                                    let y = value.location.y - 48
                                    let scale = min(1, 32 / max(1, hypot(x, y)))
                                    state = CGSize(width: x * scale, height: y * scale)
                                }
                            )
                            .onChange(of: stick) {
                                model.game.direction = SIMD2(
                                    Float(stick.width / 32),
                                    Float(stick.height / 32)
                                )
                            }
                            .accessibilityLabel("Move")
                    }
                }
                """#.utf8
            )
        ),
    ]
}
