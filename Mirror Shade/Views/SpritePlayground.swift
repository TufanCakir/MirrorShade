import SpriteKit
import SwiftUI

struct SpritePlayground: View {
    let model: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var scene = PlaygroundScene(
        size: CGSize(width: 720, height: 480)
    )
    @State private var stick: CGFloat = 0
    @State private var boxes = true
    @State private var ready = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                SpriteView(
                    scene: scene,
                    isPaused: !ready,
                    preferredFramesPerSecond: 60
                )
                .aspectRatio(1.5, contentMode: .fit)
                .overlay { if !ready { ProgressView() } }
                HStack {
                    Capsule().fill(.secondary.opacity(0.25))
                        .frame(width: 126, height: 52)
                        .overlay {
                            Circle().fill(MirrorShadeTheme.highlight).frame(
                                width: 46
                            ).offset(x: stick)
                        }
                        .gesture(
                            DragGesture(minimumDistance: 0).onChanged {
                                stick = min(40, max(-40, $0.location.x - 63))
                                scene.direction = stick / 40
                            }.onEnded { _ in
                                stick = 0
                                scene.direction = 0
                            }
                        )
                        .accessibilityLabel("Move")
                        .accessibilityAdjustableAction { direction in
                            scene.direction = direction == .increment ? 1 : -1
                            scene.run(
                                .sequence([
                                    .wait(forDuration: 0.3),
                                    .run { [weak target = scene] in
                                        target?.direction = 0
                                    },
                                ])
                            )
                        }
                    Spacer()
                    Button("Jump", systemImage: "arrow.up") { scene.jump() }
                    Button("Attack", systemImage: "bolt.fill") {
                        scene.attack()
                    }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!ready)
                Toggle("Hitboxes", isOn: $boxes)
                    .onChange(of: boxes) { _, value in scene.showBoxes = value }
            }
            .padding()
            .navigationTitle("Playground")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task {
                await scene.prepare(model)
                ready = !Task.isCancelled
            }
        }
        .preferredColorScheme(.dark)
    }
}

@MainActor
final class PlaygroundScene: SKScene {
    private struct Pose {
        let texture: SKTexture
        let hitboxes: [SpriteHitbox]
        let fps: Double
    }
    private var clips: [String: [Pose]] = [:]
    private var fallback: [Pose] = []
    private let hero = SKSpriteNode()
    private let enemy = SKShapeNode(circleOfRadius: 24)
    private let overlay = SKNode()
    private let platforms: [CGRect] = [
        CGRect(x: 0, y: 0, width: 720, height: 58),
        CGRect(x: 245, y: 142, width: 150, height: 20),
        CGRect(x: 450, y: 228, width: 146, height: 20),
    ]
    private var velocity: CGFloat = 0
    private var grounded = true
    private var cooldown = 0.0
    private var hit = false
    private var previousTime = 0.0
    private var elapsed = 0.0
    private var lastClip = ""
    private var lastIndex = -1
    var direction: CGFloat = 0
    var showBoxes = true { didSet { overlay.isHidden = !showBoxes } }

    func prepare(_ model: EditorViewModel) async {
        scaleMode = .aspectFit
        backgroundColor = UIColor(
            red: 0.065,
            green: 0.055,
            blue: 0.16,
            alpha: 1
        )
        for i in 0..<72 {
            let star = SKShapeNode(circleOfRadius: CGFloat(i % 3 + 1) * 0.6)
            star.position = CGPoint(x: (i * 191) % 720, y: 90 + (i * 137) % 386)
            star.fillColor = .white
            star.strokeColor = .clear
            star.alpha = 0.45
            addChild(star)
        }
        for rect in platforms {
            let floor = SKShapeNode(rect: rect, cornerRadius: 8)
            floor.fillColor = UIColor(
                red: 0.21,
                green: 0.18,
                blue: 0.39,
                alpha: 1
            )
            floor.strokeColor = .systemIndigo
            floor.lineWidth = 3
            addChild(floor)
        }
        enemy.position = CGPoint(x: 590, y: 84)
        enemy.fillColor = .systemPink
        enemy.strokeColor = .white
        addChild(enemy)
        hero.anchorPoint = CGPoint(x: 0.5, y: 0)
        hero.position = CGPoint(x: 110, y: 58)
        let scale = 134 / CGFloat(max(model.canvasWidth, model.canvasHeight))
        hero.size = CGSize(
            width: CGFloat(model.canvasWidth) * scale,
            height: CGFloat(model.canvasHeight) * scale
        )
        addChild(hero)
        hero.addChild(overlay)
        let frames = model.syncedFrames
        let selected = Set(model.playbackIndices)
        let ratio = min(
            1,
            256 / Double(max(model.canvasWidth, model.canvasHeight))
        )
        for (index, frame) in frames.enumerated() {
            if Task.isCancelled { return }
            let tag = model.tag(for: frame)
            let key = tag?.name ?? ""
            let motion = SpriteMotion.allCases.contains { $0.rawValue == key }
            guard selected.contains(index) || motion else { continue }
            let image = DrawingRenderer.image(
                strokes: frame.strokes,
                side: model.side,
                canvasWidth: max(1, Int(Double(model.canvasWidth) * ratio)),
                canvasHeight: max(1, Int(Double(model.canvasHeight) * ratio)),
                whiteBackground: false,
                visibleLayers: model.visibleLayers
            )
            let pose = Pose(
                texture: SKTexture(image: image),
                hitboxes: (frame.hitboxes ?? []).filter {
                    $0.side == model.side
                },
                fps: tag?.fps ?? model.fps
            )
            if motion { clips[key, default: []].append(pose) }
            if selected.contains(index) { fallback.append(pose) }
            await Task.yield()
        }
    }

    func jump() {
        guard grounded else { return }
        grounded = false
        velocity = 590
    }

    func attack() {
        guard cooldown <= 0 else { return }
        cooldown = 0.5
        hit = false
        hero.run(
            .sequence([
                .rotate(toAngle: -0.18, duration: 0.09),
                .rotate(toAngle: 0, duration: 0.17),
            ])
        )
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = min(0.05, max(0, currentTime - previousTime))
        previousTime = currentTime
        cooldown = max(0, cooldown - dt)
        hero.position.x = min(
            685,
            max(35, hero.position.x + direction * 245 * dt)
        )
        if abs(direction) > 0.05 { hero.xScale = direction < 0 ? -1 : 1 }
        let oldY = hero.position.y
        velocity -= 1050 * dt
        hero.position.y += velocity * dt
        grounded = false
        for platform in platforms
        where velocity <= 0 && oldY >= platform.maxY
            && hero.position.y <= platform.maxY
            && platform.minX...platform.maxX ~= hero.position.x
        {
            velocity = 0
            grounded = true
            hero.position.y = platform.maxY
        }
        let key =
            cooldown > 0
            ? "Attack"
            : !grounded
                ? "Jump"
                : abs(direction) > 0.7
                    ? "Run" : abs(direction) > 0.05 ? "Walk" : "Idle"
        let poses =
            clips[key] ?? (key == "Run" ? clips["Walk"] : nil) ?? fallback
        guard let first = poses.first else { return }
        if lastClip != key {
            elapsed = 0
            lastIndex = -1
            lastClip = key
        }
        elapsed += dt
        let index = Int(elapsed * max(1, first.fps)) % poses.count
        let pose = poses[index]
        if index != lastIndex {
            lastIndex = index
            hero.texture = pose.texture
            overlay.removeAllChildren()
            for box in pose.hitboxes {
                let rect = localRect(box.rect)
                let node = SKShapeNode(rect: rect)
                node.strokeColor = box.role == "body" ? .cyan : .systemRed
                node.lineWidth = 2
                overlay.addChild(node)
            }
        }
        if cooldown > 0 && !hit {
            let attacks = pose.hitboxes.filter { $0.role == "attack" }
            let point = hero.convert(enemy.position, from: self)
            let overlaps =
                attacks.isEmpty
                ? CGRect(x: 0, y: 0, width: 110, height: 120).contains(point)
                : attacks.contains {
                    localRect($0.rect).insetBy(dx: -24, dy: -24).contains(point)
                }
            if overlaps {
                hit = true
                enemy.run(
                    .sequence([
                        .scale(to: 0.45, duration: 0.12),
                        .scale(to: 1, duration: 0.3),
                    ])
                )
                for n in 0..<12 {
                    let spark = SKShapeNode(circleOfRadius: 3)
                    spark.position = enemy.position
                    spark.fillColor = .yellow
                    addChild(spark)
                    let a = Double(n) * .pi / 6
                    spark.run(
                        .sequence([
                            .group([
                                .moveBy(
                                    x: cos(a) * 70,
                                    y: sin(a) * 70,
                                    duration: 0.35
                                ),
                                .fadeOut(withDuration: 0.35),
                            ]), .removeFromParent(),
                        ])
                    )
                }
            }
        }
    }

    private func localRect(_ r: CGRect) -> CGRect {
        CGRect(
            x: (r.minX - 0.5) * hero.size.width,
            y: (1 - r.maxY) * hero.size.height,
            width: r.width * hero.size.width,
            height: r.height * hero.size.height
        )
    }
}
