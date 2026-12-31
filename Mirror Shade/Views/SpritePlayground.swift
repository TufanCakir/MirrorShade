import ImageIO
import PhotosUI
import SpriteKit
import SwiftUI

nonisolated struct PlaygroundLayout: Codable, Equatable {
    var positions = [
        "move": CGPoint(x: 135, y: 560),
        "jump": CGPoint(x: 504, y: 560),
        "attack": CGPoint(x: 645, y: 560),
    ]
    var images: [String: Data] = [:]
}

private struct PlaygroundSurface: UIViewRepresentable {
    let scene: PlaygroundScene

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.presentScene(scene)
        view.isPaused = false
        return view
    }

    func updateUIView(_ view: SKView, context: Context) {
        if view.scene !== scene { view.presentScene(scene) }
    }

    static func dismantleUIView(_ view: SKView, coordinator: ()) {
        view.presentScene(nil)
    }
}

struct SpritePlayground: View {
    let model: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var scene: PlaygroundScene?
    @State private var stick: CGFloat = 0
    @State private var boxes = true
    @State private var animated = false
    @State private var editing = false
    @State private var selected = "jump"
    @State private var dragOrigins: [String: CGPoint] = [:]
    @State private var photo: PhotosPickerItem?
    @State private var share: EditorViewModel.ShareRequest?
    @State private var failed = false
    @State private var skins: [String: UIImage] = [:]

    @State private var showCustomization = false

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width > proxy.size.height
            Group {
                if wide {
                    if let scene {
                        fullscreen(scene, size: proxy.size)
                    } else {
                        ProgressView().frame(
                            maxWidth: .infinity,
                            maxHeight: .infinity
                        )
                    }
                } else {
                    portrait
                }
            }
            .onChange(of: proxy.size) {
                scene?.direction = 0
                stick = 0
                dragOrigins.removeAll()
                showCustomization = false
            }
        }
        .onChange(of: animated) { scene?.animated = animated }
        .onChange(of: boxes) { scene?.showBoxes = boxes }
        .onChange(of: editing) {
            scene?.direction = 0
            stick = 0
            dragOrigins.removeAll()
            scene?.isPaused = editing
        }
        .sheet(item: $share) { ActivityView(items: $0.urls) }
        .alert("Could not import or export the file.", isPresented: $failed) {
            Button("OK") {}
        }
        .task {
            guard scene == nil else { return }
            skins = model.playground.images.compactMapValues {
                UIImage(data: $0)
            }
            let prepared = PlaygroundScene(
                size: CGSize(width: 720, height: 480)
            )
            await prepared.prepare(model)
            if !Task.isCancelled { scene = prepared }
        }
        .preferredColorScheme(.dark)
    }

    private var portrait: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let scene {
                        GeometryReader { proxy in
                            let scale = proxy.size.width / 720
                            ZStack(alignment: .topLeading) {
                                Color.secondary.opacity(0.12)
                                PlaygroundSurface(scene: scene)
                                    .frame(
                                        width: proxy.size.width,
                                        height: 480 * scale
                                    )
                                ForEach(["move", "jump", "attack"], id: \.self)
                                { key in
                                    control(key, scene: scene, scale: scale)
                                }
                            }
                            .coordinateSpace(name: "stage")
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .aspectRatio(720.0 / 640, contentMode: .fit)
                        .scrollDisabled(editing)
                        options
                        if editing { customization }
                    } else {
                        ProgressView().frame(height: 300)
                    }
                }
                .frame(maxWidth: 620)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Playground")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { exportButton }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var options: some View {
        Toggle("Play animations", isOn: $animated)
        Toggle("Hitboxes", isOn: $boxes)
        Toggle("Edit controls", isOn: $editing)
    }

    private var exportButton: some View {
        Button("Export playable HTML", systemImage: "square.and.arrow.up") {
            guard let scene else { return }
            do {
                let url = try scene.export(layout: model.playground)
                share = .init(urls: [url])
            } catch { failed = true }
        }
        .disabled(scene == nil)
    }

    private func fullscreen(_ scene: PlaygroundScene, size: CGSize) -> some View
    {
        let scale = min(0.78, size.width / 820, size.height / 500)
        return ZStack(alignment: .topLeading) {
            Color(uiColor: scene.backgroundColor).ignoresSafeArea()
            PlaygroundSurface(scene: scene)
                .aspectRatio(720.0 / 480, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            ForEach(["move", "jump", "attack"], id: \.self) { key in
                control(key, scene: scene, scale: scale, viewport: size)
            }
            HStack {
                if !editing { Button("Done") { dismiss() } }
                Spacer()
                if editing {
                    Button("Control", systemImage: "gamecontroller") {
                        showCustomization = true
                    }
                    .popover(isPresented: $showCustomization) {
                        ScrollView { customization.padding() }
                            .frame(idealWidth: 350, idealHeight: 290)
                            .presentationCompactAdaptation(.popover)
                    }
                    Button("Done") { editing = false }
                } else {
                    exportButton
                    Menu {
                        options
                    } label: {
                        Label("Settings", systemImage: "slider.horizontal.3")
                    }
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .tint(.white)
            .padding(.horizontal, 12)
            .padding(.top, 4)
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(name: "stage")
    }

    private var customization: some View {
        VStack(spacing: 14) {
            Text("Drag the controls to reposition them.")
                .font(.footnote).foregroundStyle(.secondary)
            Picker("Control", selection: $selected) {
                Text("Move").tag("move")
                Text("Jump").tag("jump")
                Text("Attack").tag("attack")
            }
            .pickerStyle(.segmented)
            PhotosPicker(selection: $photo, matching: .images) {
                Label("Choose button image", systemImage: "photo")
            }
            .task(id: photo) {
                guard let photo else { return }
                let key = selected
                defer { if self.photo == photo { self.photo = nil } }
                guard
                    let data = try? await photo.loadTransferable(
                        type: Data.self
                    ),
                    let source = CGImageSourceCreateWithData(
                        data as CFData,
                        nil
                    ),
                    let cg = CGImageSourceCreateThumbnailAtIndex(
                        source,
                        0,
                        [
                            kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceCreateThumbnailWithTransform: true,
                            kCGImageSourceThumbnailMaxPixelSize: 512,
                        ] as CFDictionary
                    ),
                    let png = UIImage(cgImage: cg).pngData()
                else {
                    if !Task.isCancelled { failed = true }
                    return
                }
                guard !Task.isCancelled else { return }
                skins[key] = UIImage(cgImage: cg)
                model.playground.images[key] = png
            }
            Button("Remove button image") {
                skins[selected] = nil
                model.playground.images[selected] = nil
            }
            .disabled(skins[selected] == nil)
            Button("Reset positions") {
                model.playground.positions = PlaygroundLayout().positions
            }
        }
        .buttonStyle(.bordered)
    }

    private func control(
        _ key: String,
        scene: PlaygroundScene,
        scale: CGFloat,
        viewport: CGSize? = nil
    ) -> some View {
        let move = key == "move"
        let half: CGFloat = move ? 112 : 56
        let point = model.playground.positions[key] ?? .zero
        // Keep saved positions in the original 720 × 640 export coordinate space.
        let top: CGFloat = viewport == nil ? 0 : 56
        let travel = max(
            1,
            (viewport?.height ?? 640 * scale) - top - 112 * scale
        )
        // Give the extra landscape width to the middle of the stage so the
        // controls stay close to the thumbs and clear of the spawn points.
        let extra = max(0, (viewport?.width ?? 720 * scale) - 720 * scale)
        func screenX(_ x: CGFloat) -> CGFloat {
            x * scale + extra * min(1, max(0, (x - 250) / 200))
        }
        func layoutX(_ x: CGFloat) -> CGFloat {
            if x <= 250 * scale { return x / scale }
            if x >= 450 * scale + extra { return (x - extra) / scale }
            return 250 + (x - 250 * scale) / (scale + extra / 200)
        }
        let yScale = travel / 528
        let center = CGPoint(
            x: screenX(point.x),
            y: top + 56 * scale + (point.y - 56) * yScale
        )
        let name: LocalizedStringKey =
            move ? "Move" : key == "jump" ? "Jump" : "Attack"
        return ZStack {
            if move { Capsule().fill(.secondary.opacity(0.25)) }
            Group {
                if let image = skins[key] {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    Circle().fill(MirrorShadeTheme.highlight)
                        .overlay {
                            if !move {
                                Image(
                                    systemName: key == "jump"
                                        ? "arrow.up" : "bolt.fill"
                                )
                                .foregroundStyle(.black)
                            }
                        }
                }
            }
            .frame(width: 104 * scale, height: 104 * scale)
            .offset(x: move ? stick * scale : 0)
        }
        .frame(width: half * 2 * scale, height: 112 * scale)
        .overlay {
            if editing && selected == key {
                Capsule().stroke(.cyan, lineWidth: 2)
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("stage"))
                .onChanged { value in
                    guard scale > 0 else { return }
                    if editing {
                        selected = key
                        let origin = dragOrigins[key] ?? point
                        dragOrigins[key] = origin
                        model.playground.positions[key] = CGPoint(
                            x: min(
                                720 - half,
                                max(
                                    half,
                                    layoutX(
                                        screenX(origin.x)
                                            + value.translation.width
                                    )
                                )
                            ),
                            y: min(
                                584,
                                max(
                                    56,
                                    origin.y + value.translation.height / yScale
                                )
                            )
                        )
                    } else if move {
                        stick = min(
                            56,
                            max(-56, (value.location.x - center.x) / scale)
                        )
                        scene.direction = stick / 56
                    }
                }
                .onEnded { _ in
                    dragOrigins[key] = nil
                    if move {
                        stick = 0
                        scene.direction = 0
                    } else if !editing {
                        key == "jump" ? scene.jump() : scene.attack()
                    }
                }
        )
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            if editing {
                selected = key
            } else if move {
                scene.step(1)
            } else if key == "jump" {
                scene.jump()
            } else {
                scene.attack()
            }
        }
        .accessibilityAdjustableAction { adjustment in
            if move && !editing {
                scene.step(adjustment == .increment ? 1 : -1)
            }
        }
        .opacity(viewport != nil && !editing ? 0.82 : 1)
        .position(center)
        .zIndex(editing && key == selected ? 1 : 0)
    }
}

@MainActor
final class PlaygroundScene: SKScene {
    private struct Pose {
        let texture: SKTexture
        let index: Int
        let hitboxes: [SpriteHitbox]
        let fps: Double
    }
    private var current: [Pose] = []
    private var artwork: [UIImage] = []
    var animated = false {
        didSet { lastClip = "" }
    }

    func step(_ sign: CGFloat) {
        direction = sign
        run(
            .sequence([
                .wait(forDuration: 0.3),
                .run { [weak self] in
                    self?.direction = 0
                },
            ])
        )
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
            guard
                selected.contains(index) || motion
                    || index == model.currentFrameIndex
            else { continue }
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
                index: artwork.count,
                hitboxes: (frame.hitboxes ?? []).filter {
                    $0.side == model.side
                },
                fps: tag?.fps ?? model.fps
            )
            artwork.append(image)
            if index == model.currentFrameIndex {
                current = [pose]
                hero.texture = pose.texture
            }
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
        let sequence =
            clips[key] ?? (key == "Run" ? clips["Walk"] : nil) ?? fallback
        let poses = animated && !sequence.isEmpty ? sequence : current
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

    func export(layout: PlaygroundLayout) throws -> URL {
        struct Frame: Encodable {
            let png: Data
            let boxes: [SpriteHitbox]
            let fps: Double
        }
        struct Game: Encodable {
            let layout: PlaygroundLayout
            let frames: [Int: Frame]
            let animations: [String: [Int]]
            let size: CGSize
            let platforms: [CGRect]
            let showBoxes: Bool
        }
        var groups = animated ? clips : [:]
        groups["default"] = animated && !fallback.isEmpty ? fallback : current
        var frames: [Int: Frame] = [:]
        for pose in groups.values.joined() where frames[pose.index] == nil {
            guard let png = artwork[pose.index].pngData() else {
                throw CocoaError(.fileWriteUnknown)
            }
            frames[pose.index] = Frame(
                png: png,
                boxes: pose.hitboxes,
                fps: pose.fps
            )
        }
        let game = Game(
            layout: layout,
            frames: frames,
            animations: groups.mapValues { $0.map(\.index) },
            size: hero.size,
            platforms: platforms,
            showBoxes: showBoxes
        )
        let data = try JSONEncoder().encode(game)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let url = directory.appendingPathComponent("Playground.html")
        try PlaygroundPage.html(data).write(
            to: url,
            atomically: true,
            encoding: .utf8
        )
        return url
    }
}
