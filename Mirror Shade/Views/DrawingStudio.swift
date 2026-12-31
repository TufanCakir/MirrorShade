import QuickLook
import RealityKit
import SwiftUI

extension DrawingUSDZ.Stroke.Brush {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .smooth: "Smooth"
        case .raise: "Raise"
        case .lower: "Lower surface"
        case .move: "Move"
        case .flatten: "Flatten"
        case .inflate: "Inflate"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .smooth: "water.waves"
        case .raise: "mountain.2"
        case .lower: "arrow.down.to.line"
        case .move: "arrow.up.and.down.and.arrow.left.and.right"
        case .flatten: "rectangle.compress.vertical"
        case .inflate: "arrow.up.left.and.arrow.down.right"
        }
    }
}

struct StudioSession {
    var settings = DrawingUSDZ.Settings()
    var clip = StudioRig()
    var rigged = false
    var timeline = false
    var frame = 0
    var loop = true
    enum Surface: Hashable { case original, wireframe, clay }
    var surface = Surface.original
    var showCount = false
    var depth: Float = 12
    var zoom: Float = 1
    var pan = SIMD2<Float>.zero
    var angle = CGSize(width: -0.4, height: 0.2)
}

@available(iOS 18.0, *)
struct DrawingStudio: View {
    let model: EditorViewModel
    @Binding var session: StudioSession
    @Binding var showStudio: Bool
    @State private var selectedTool: StudioTool?
    @State private var overlay: StudioBoneOverlay?
    @State private var editing = false
    @State private var visible = true
    @State private var bone = 1
    @State private var rootRestY: Float = 0
    @State private var playing = false
    @State private var updating = true

    @State private var materials: [Entity.ID: [any RealityKit.Material]] = [:]
    @State private var entity: Entity?
    @State private var previewRoot = Entity()
    @State private var image: CGImage?
    @State private var failure: LocalizedStringKey?
    @State private var previewURL: URL?
    @State private var photoURL: URL?
    @State private var gameFolder: URL?
    @State private var shareURL: URL?
    @State private var exporting = false
    @State private var posing = false
    @State private var snap = true
    @State private var projection = StudioProjection()
    @State private var picked: Int?
    @State private var camera = PerspectiveCamera()
    @State private var neutral = false
    @State private var showGrid = true
    @State private var grid = makeGrid()
    @State private var triangleCount = 0
    @State private var brush: DrawingUSDZ.Stroke.Brush?
    @State private var brushRadius: Float = 0.015
    @State private var samples: [SIMD2<Float>] = []
    @State private var cursor: CGPoint?
    @State private var draft: StudioRig?

    var body: some View {
        VStack(spacing: 6) {
            EditorHeader(model: model, showStudio: $showStudio) {
                previewActions
            }
            studioToolbar
            if gameFolder == nil && photoURL == nil {
                preview.clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                Color.clear
            }
            Group {
                if session.timeline {
                    StudioTimeline(
                        clip: $session.clip,
                        frame: $session.frame,
                        playing: $playing,
                        loop: $session.loop,
                        source: sourceRig,
                        ready: entity != nil && !updating,
                        bone: $bone,
                        editing: $editing,
                        visible: $visible,
                        pose: $posing,
                        snap: $snap
                    ) {
                        editing = false
                        posing = false
                        session.timeline = false
                    }
                } else {
                    StudioDock(session: $session, selection: $selectedTool) {
                        brush = nil
                        if !session.rigged { activateRig() }
                        session.timeline = true
                    }
                }
            }
            .disabled(exporting)
        }
        .tint(MirrorShadeTheme.highlight)
        .onChange(of: session.settings.inflate) {
            if !session.settings.inflate && selectedTool == .strength {
                selectedTool = nil
            }
        }
        .sheet(
            isPresented: Binding(
                get: { shareURL != nil },
                set: { if !$0 { shareURL = nil } }
            )
        ) {
            if let shareURL { ActivityView(items: [shareURL]) }
        }
        .quickLookPreview($previewURL)
        .onChange(of: previewURL) { previous, current in
            if current == nil, let previous {
                try? FileManager.default.removeItem(
                    at: previous.deletingLastPathComponent()
                )
            }
        }
        .onChange(of: photoURL) { previous, current in
            if current == nil, let previous {
                try? FileManager.default.removeItem(
                    at: previous.deletingLastPathComponent()
                )
            }
        }
        .fullScreenCover(
            isPresented: Binding(
                get: { photoURL != nil },
                set: { if !$0 { photoURL = nil } }
            )
        ) {
            if let photoURL {
                StudioPhoto(
                    url: photoURL,
                    angle: session.angle,
                    clip: session.rigged ? session.clip : nil,
                    frame: session.frame
                )
            }
        }
        .fullScreenCover(
            isPresented: Binding(
                get: { gameFolder != nil },
                set: { if !$0 { gameFolder = nil } }
            )
        ) {
            if let gameFolder { GameView(folder: gameFolder) }
        }
        .onChange(of: gameFolder) { old, new in
            if let old, new == nil {
                try? FileManager.default.removeItem(at: old)
            }
        }
        .task(id: playing) {
            while playing && !Task.isCancelled {
                let delay = 1 / (24 * session.clip.speed)
                do { try await Task.sleep(for: .seconds(delay)) } catch {
                    return
                }
                if updating { continue }
                if session.frame >= 24 {
                    if !session.loop {
                        session.frame = 0
                        playing = false
                        return
                    }
                    session.frame = 0
                } else {
                    session.frame += 1
                }
            }
        }
        .onAppear {
            if session.rigged && session.clip.skeleton == .drawing
                && session.clip.source != sourceRig
            {
                if let sourceRig {
                    session.clip.source = sourceRig
                    session.clip.offsets = [:]
                } else {
                    session.clip = StudioRig()
                }
            }
        }
        .task(id: gameFolder == nil ? previewSettings : nil) {
            if gameFolder == nil { await prepare() }
        }
    }

    private static func makeGrid() -> Entity {
        let grid = Entity()
        let box = MeshResource.generateBox(size: 1)
        let line = UnlitMaterial(color: .darkGray)
        for i in -10...10 {
            let offset = Float(i) * 0.025
            for alongX in [true, false] {
                let entity = ModelEntity(mesh: box, materials: [line])
                let width: Float = i == 0 ? 0.0007 : 0.00035
                entity.scale =
                    alongX ? [0.5, width, width] : [width, width, 0.5]
                entity.position = alongX ? [0, 0, offset] : [offset, 0, 0]
                grid.addChild(entity)
            }
        }
        return grid
    }

    private func resetView() {
        session.angle = StudioSession().angle
        session.zoom = 1
        session.pan = .zero
    }

    private var viewportControls: some View {
        HStack(spacing: 0) {
            Button {
                showGrid.toggle()
            } label: {
                Image(systemName: "grid").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Grid")
            .accessibilityAddTraits(showGrid ? .isSelected : [])
            .foregroundStyle(showGrid ? Color.accentColor : Color.secondary)
            if session.timeline && session.rigged {
                Button {
                    playing = false
                    session.frame = 0
                    session.clip.resetPose()
                    neutral = true
                } label: {
                    Image(systemName: "backward.end.fill").frame(
                        width: 44,
                        height: 44
                    )
                }
                .accessibilityLabel("Reset pose")
                if session.clip.skeleton == .humanoid {
                    Button {
                        guard let pose = overlay?.tPose(session.clip) else {
                            return
                        }
                        playing = false
                        session.frame = 0
                        session.clip = pose
                        neutral = true
                        editing = false
                        posing = true
                        visible = true
                        resetView()
                        session.angle = .zero
                    } label: {
                        Text("T-pose")
                            .padding(.horizontal, 8)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .disabled(updating || overlay?.tPose(session.clip) == nil)
                }
            }
        }
        .font(.subheadline.bold())
        .background(.regularMaterial, in: Capsule())
        .padding(8)
    }

    @State private var cursorSize: CGFloat = 32

    private var brushControls: some View {
        VStack(spacing: 0) {
            Menu {
                Button("Rotate", systemImage: "rotate.3d") { brush = nil }
                ForEach(DrawingUSDZ.Stroke.Brush.allCases, id: \.self) { tool in
                    Button {
                        startBrush(tool)
                    } label: {
                        Label(tool.title, systemImage: tool.symbol)
                    }
                }
                Picker("Brush size", selection: $brushRadius) {
                    Text("Small").tag(Float(0.0075))
                    Text("Medium").tag(Float(0.015))
                    Text("Large").tag(Float(0.03))
                }
            } label: {
                Image(systemName: brush?.symbol ?? "paintbrush")
                    .foregroundStyle(
                        brush == nil ? MirrorShadeTheme.text : Color.orange
                    )
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(brush?.title ?? "Sculpt")
            if brush != nil {
                Button {
                    brush = nil
                } label: {
                    Image(systemName: "checkmark").frame(width: 44, height: 44)
                }.accessibilityLabel("Done")
            }
            if !session.settings.strokes.isEmpty {
                Button {
                    session.settings.strokes.removeLast()
                } label: {
                    Image(systemName: "arrow.uturn.backward").frame(
                        width: 44,
                        height: 44
                    )
                }.accessibilityLabel("Undo brush stroke")
            }
        }
        .background(.regularMaterial, in: Capsule())
        .padding(8)
    }

    private func startBrush(_ tool: DrawingUSDZ.Stroke.Brush) {
        playing = false
        session.angle = .zero
        brush = tool
    }

    private func paint(_ point: CGPoint, _ ended: Bool, _ cancelled: Bool) {
        defer {
            if ended {
                cursor = nil
                samples.removeAll()
            }
        }
        guard !cancelled, let brush, let content = projection.content,
            let drawing = entity?.findEntity(named: "Drawing"),
            let ray = content.ray(through: point, in: .local, to: .scene)
        else { return }
        let inverse = simd_inverse(drawing.transformMatrix(relativeTo: nil))
        let origin = inverse * SIMD4(ray.origin, 1)
        let direction = inverse * SIMD4(ray.direction, 0)
        guard abs(direction.z) > 0.00001 else { return }
        let hit = origin - direction * (origin.z / direction.z)
        let target = SIMD2(hit.x, hit.y)
        cursor = point
        let edge = drawing.convert(
            position: [hit.x + brushRadius, hit.y, 0],
            to: nil
        )
        if let projected = content.project(point: edge, to: .local) {
            cursorSize = 2 * abs(projected.x - point.x)
        }
        if brush == .move {
            if samples.isEmpty { samples = [target] }
            guard ended, let start = samples.first,
                simd_distance(start, target) > 0.00001
            else { return }
            samples.append(target)
        } else if let last = samples.last {
            let distance = simd_distance(last, target)
            let steps = min(256, Int(distance / (brushRadius * 0.25)))
            if steps > 0 {
                for i in 1...steps {
                    samples.append(
                        last + (target - last) * (Float(i) / Float(steps))
                    )
                }
            }
        } else {
            samples.append(target)
        }
        if ended {
            session.settings.strokes.append(
                .init(brush: brush, radius: brushRadius, points: samples)
            )
        }
    }

    private var paintHandler: ((CGPoint, Bool, Bool) -> Void)? {
        guard brush != nil else { return nil }
        return { point, ended, cancelled in paint(point, ended, cancelled) }
    }

    private var gestureSurface: some View {
        StudioGestures(
            paint: paintHandler,
            manipulate: session.timeline && visible
                && (editing || posing),
            pick: { point in
                picked = overlay?.nearest(point)
                if let picked {
                    playing = false
                    bone = picked
                }
                return picked != nil
            },
            move: { start, current, ended in
                guard let picked, let overlay else { return }
                let moved = overlay.moved(
                    session.clip,
                    index: picked,
                    from: start,
                    to: current,
                    editing: editing,
                    snap: snap
                )
                if ended {
                    if start != current { session.clip = moved }
                    draft = nil
                    self.picked = nil
                } else {
                    draft = moved
                }
            },
            rotate: { delta in
                session.angle.width += delta.width / 120
                session.angle.height += delta.height / 120
            },
            translate: { delta, height in
                guard height > 0 else { return }
                let scale =
                    0.76 * tan(Float.pi / 6)
                    / (Float(height) * session.zoom)
                session.pan +=
                    SIMD2(Float(delta.width), -Float(delta.height))
                    * scale
            },
            zoom: { factor in
                session.zoom = min(
                    6,
                    max(0.5, session.zoom * Float(factor))
                )
            }
        )
    }

    private var preview: some View {
        ZStack {
            if let entity {
                RealityView { content in
                    content.camera = .virtual
                    camera.camera.fieldOfViewOrientation = .vertical
                    camera.look(
                        at: .zero,
                        from: [0, 0, 0.38],
                        relativeTo: nil
                    )
                    content.add(camera)
                    let backdrop = ModelEntity(
                        mesh: .generatePlane(width: 4, height: 4),
                        materials: [UnlitMaterial(color: .gray)]
                    )
                    backdrop.position.z = -0.5
                    content.add(backdrop)
                    content.add(previewRoot)
                    content.add(grid)
                } update: { content in
                    projection.content = content
                    camera.camera.fieldOfViewInDegrees =
                        2 * atan(tan(Float.pi / 6) / session.zoom) * 180
                        / Float.pi
                    entity.position = [session.pan.x, session.pan.y, 0]
                    grid.isEnabled = showGrid
                    entity.scale.z = session.depth / 12
                    if session.rigged,
                        let mesh = entity.findEntity(named: "Drawing")
                            as? ModelEntity
                    {
                        var pose = draft ?? session.clip
                        if brush != nil {
                            pose.resetPose()
                            pose.strength = 0
                        }
                        if neutral && !playing && session.frame == 0 {
                            pose.strength = 0
                        }
                        if editing {
                            pose.strength = 0
                            pose.offsets = [:]
                            pose.tilt = nil
                        }
                        pose.apply(
                            to: mesh,
                            frame: brush == nil ? session.frame : 0,
                            restY: rootRestY
                        )
                        overlay?.update(
                            projection: projection,
                            mesh: mesh,
                            clip: pose,
                            selection: bone,
                            visible: session.timeline && visible,
                            editing: editing,
                            playing: playing
                        )
                    }
                    let yaw = Float(session.angle.width)
                    let pitch = Float(session.angle.height)
                    entity.orientation =
                        simd_quatf(angle: pitch, axis: [1, 0, 0])
                        * simd_quatf(angle: yaw, axis: [0, 1, 0])
                    grid.orientation = entity.orientation
                    grid.position =
                        entity.position
                        + entity.orientation.act([0, -0.105, 0])
                }
                .onChange(of: playing) { if playing { neutral = false } }
                .onChange(of: session.frame) {
                    if session.frame != 0 { neutral = false }
                }
                .onChange(of: session.surface) { _, _ in
                    applyMaterials(entity)
                }
                .overlay {
                    gestureSurface
                }
                .overlay {
                    if let cursor {
                        Circle().stroke(.orange, lineWidth: 2)
                            .frame(width: cursorSize, height: cursorSize)
                            .position(cursor)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topLeading) { viewportControls }
                .overlay(alignment: .bottomLeading) {
                    if session.showCount {
                        Text("Triangles: \(triangleCount)")
                            .font(.caption.monospacedDigit())
                            .padding(8)
                            .background(.regularMaterial, in: Capsule())
                            .padding(8)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if !session.timeline { brushControls }
                }
                .onDisappear {
                    projection.content = nil
                    draft = nil
                    picked = nil
                }
                .overlay { if updating { ProgressView() } }
            } else {
                Spacer()
                if updating { ProgressView() }
                Spacer()
            }
            if let failure {
                Text(failure).multilineTextAlignment(.center).padding()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var resolutionMenu: some View {
        Menu {
            Picker(
                "Mesh Resolution",
                selection: Binding(
                    get: { session.settings.resolution },
                    set: { value in
                        if session.settings.resolution == 64 && value != 64
                            && session.surface == .clay
                        {
                            session.surface = .original
                        }
                        session.settings.resolution = value
                        if value == 64 {
                            session.surface = .clay
                            session.showCount = true
                        }
                    }
                )
            ) {
                Text("Low poly · 64").tag(64)
                Text(verbatim: "128").tag(128)
                Text(verbatim: "192").tag(192)
                Text(verbatim: "256").tag(256)
                Text(verbatim: "320").tag(320)
            }
            Toggle("Triangle count", isOn: $session.showCount)
        } label: {
            VStack(spacing: 1) {
                Image(systemName: "square.grid.3x3")
                Text(session.settings.resolution, format: .number).font(
                    .caption2
                )
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Mesh Resolution")
        .accessibilityValue(
            session.settings.resolution == 64 && session.surface == .clay
                ? Text("Low poly preview")
                : Text(session.settings.resolution, format: .number)
        )
    }

    private var surfaceMenu: some View {
        Menu {
            Picker("Surface", selection: $session.surface) {
                Label("Original", systemImage: "cube").tag(
                    StudioSession.Surface.original
                )
                Label("Wireframe", systemImage: "triangleshape").tag(
                    StudioSession.Surface.wireframe
                )
                Label("Gray model", systemImage: "cube.fill").tag(
                    StudioSession.Surface.clay
                )
            }
            Toggle("Triangle count", isOn: $session.showCount)
        } label: {
            Image(
                systemName: session.surface == .clay
                    ? "cube.fill" : "triangleshape"
            )
            .foregroundStyle(
                session.surface == .wireframe
                    ? Color.orange : MirrorShadeTheme.text
            )
            .frame(width: 36, height: 34)
            .background(MirrorShadeTheme.button, in: .rect(cornerRadius: 10))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Surface")
    }

    private var studioToolbar: some View {
        HStack(spacing: 2) {
            Menu {
                Picker("3D Shape", selection: $session.settings.inflate) {
                    Label("Extrude", systemImage: "cube").tag(false)
                    Label("Inflate", systemImage: "circle.hexagongrid").tag(
                        true
                    )
                }
                Button("Rig and animate", systemImage: "figure.stand") {
                    brush = nil
                    if !session.rigged { activateRig() }
                    session.timeline = true
                }
                if session.rigged {
                    Button("Disable rig", systemImage: "stop.circle") {
                        playing = false
                        editing = false
                        session.rigged = false
                        session.timeline = false
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(
                        systemName: session.settings.inflate
                            ? "circle.hexagongrid" : "cube"
                    )
                    Text(session.settings.inflate ? "Inflate" : "Extrude")
                        .font(.subheadline.bold())
                        .lineLimit(1)
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .padding(.horizontal, 8)
                .frame(height: 34)
                .background(
                    MirrorShadeTheme.accent.opacity(0.25),
                    in: .rect(cornerRadius: 10)
                )
                .foregroundStyle(MirrorShadeTheme.highlight)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            Spacer(minLength: 0)
            resolutionMenu
            surfaceMenu
            toolbarButton("Reset view", "arrow.counterclockwise") {
                resetView()
                if brush != nil { session.angle = .zero }
            }
            toolbarButton("RealityKit game (ZIP)", "archivebox") {
                Task { await present(.kit) }
            }
            .disabled(updating || entity == nil)
        }
        .buttonStyle(.plain)
        .disabled(exporting)
    }

    private var previewActions: some View {
        HStack(spacing: 0) {
            toolbarButton("Game Preview", "gamecontroller.fill", active: true) {
                Task { await present(.game) }
            }
            toolbarButton("Quick Look", "eye") {
                Task { await present(.preview) }
            }
            toolbarButton("Photo Studio", "camera") {
                Task { await present(.photo) }
            }
            Menu {
                Section("Apple Formats") {
                    ForEach(StudioExport.allCases.prefix(5), id: \.self) {
                        format in
                        exportButton(format)
                    }
                }
                Section("General Formats") {
                    ForEach(StudioExport.allCases.dropFirst(5), id: \.self) {
                        format in
                        exportButton(format)
                    }
                }
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .foregroundStyle(MirrorShadeTheme.highlight)
                    .frame(width: 36, height: 34)
                    .background(
                        MirrorShadeTheme.accent.opacity(0.25),
                        in: .rect(cornerRadius: 10)
                    )
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Export 3D Model")
            .help("Export 3D Model")
        }
        .disabled(exporting || updating || entity == nil)
        .opacity(exporting || updating || entity == nil ? 0.5 : 1)
        .overlay { if exporting { ProgressView() } }
    }

    private func toolbarButton(
        _ title: LocalizedStringKey,
        _ symbol: String,
        active: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .foregroundStyle(
                    active ? MirrorShadeTheme.highlight : MirrorShadeTheme.text
                )
                .frame(width: 36, height: 34)
                .background(
                    active
                        ? MirrorShadeTheme.accent.opacity(0.25)
                        : MirrorShadeTheme.button,
                    in: .rect(cornerRadius: 10)
                )
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(title)
        .help(title)
    }

    private func countTriangles(_ node: Entity) -> Int {
        var count = 0
        if let mesh = node.components[ModelComponent.self]?.mesh {
            for model in mesh.contents.models {
                for part in model.parts {
                    count += (part.triangleIndices?.count ?? 0) / 3
                }
            }
        }
        for child in node.children { count += countTriangles(child) }
        return count
    }

    private func applyMaterials(_ node: Entity) {
        if var component = node.components[ModelComponent.self] {
            if session.surface != .original {
                if materials[node.id] == nil {
                    materials[node.id] = component.materials
                }
                if session.surface == .wireframe {
                    var material = UnlitMaterial(color: .systemOrange)
                    material.triangleFillMode = .lines
                    component.materials = component.materials.map { _ in
                        material
                    }
                } else {
                    let clay = SimpleMaterial(
                        color: .lightGray,
                        roughness: 0.95,
                        isMetallic: false
                    )
                    component.materials = component.materials.map { _ in clay }
                }
            } else if let original = materials.removeValue(forKey: node.id) {
                component.materials = original
            }
            node.components.set(component)
        }
        for child in node.children where child !== overlay?.root {
            applyMaterials(child)
        }
    }

    private var sourceRig: SpriteRig? {
        guard model.frames.indices.contains(model.currentFrameIndex),
            let rig = model.frames[model.currentFrameIndex].skeleton,
            (2...64).contains(rig.joints.count),
            rig.boundSide == nil || rig.boundSide == model.side
        else { return nil }
        return rig
    }

    private func activateRig() {
        if let sourceRig {
            session.clip = StudioRig(
                skeleton: .drawing,
                motion: .original,
                source: sourceRig
            )
        }
        session.frame = 0
        session.rigged = true
    }

    // Pose changes update RealityKit directly. Rebuild only for mesh or material changes.
    private var previewSettings: DrawingUSDZ.Settings {
        var settings = session.settings
        if session.rigged {
            settings.clip = StudioRig(
                skeleton: session.clip.skeleton,
                skin: session.clip.skin,
                source: session.clip.source,
                edited: session.clip.edited,
                depths: session.clip.depths,
                tint: session.clip.tint
            )
        }
        return settings
    }

    private func prepare() async {
        updating = true
        defer { if !Task.isCancelled { updating = false } }
        failure = nil
        image =
            image
            ?? DrawingRenderer.image(
                strokes: model.strokes,
                side: model.side,
                canvasWidth: model.canvasWidth,
                canvasHeight: model.canvasHeight,
                whiteBackground: false,
                visibleLayers: model.visibleLayers
            ).cgImage
        do {
            if entity != nil { try await Task.sleep(for: .milliseconds(300)) }
            let url = try await makeFile(millimeters: 12, previewOnly: true)
            defer {
                try? FileManager.default.removeItem(
                    at: url.deletingLastPathComponent()
                )
            }
            let drawing = try await Entity(contentsOf: url)
            let bounds = drawing.visualBounds(relativeTo: nil)
            drawing.position -= bounds.center
            let root = Entity()
            let centered = Entity()
            centered.addChild(drawing)
            let span = max(bounds.extents.x, bounds.extents.y, 0.06)
            centered.scale = SIMD3(repeating: min(3, 0.2 / span))
            root.addChild(centered)
            try Task.checkCancellation()
            materials.removeAll()
            triangleCount = countTriangles(root)
            if session.surface != .original { applyMaterials(root) }
            let mesh = drawing.findEntity(named: "Drawing") as? ModelEntity
            rootRestY = mesh?.jointTransforms.first?.translation.y ?? 0
            overlay = nil
            if session.rigged, let mesh, let image {
                let bones = StudioBoneOverlay(
                    clip: session.clip,
                    bounds: bounds,
                    image: image
                )
                mesh.addChild(bones.root)
                overlay = bones
            }
            // Keep the camera and rendering surface alive across mesh rebuilds.
            previewRoot.children.removeAll()
            previewRoot.addChild(root)
            entity = root
        } catch DrawingUSDZ.Failure.empty {
            guard !Task.isCancelled else { return }
            entity = nil
            failure =
                "Draw a visible shape on this side first. Very thin lines may need a thicker brush."
        } catch {
            guard !Task.isCancelled else { return }
            entity = nil
            failure = "Could not load the 3D preview."
        }
    }

    private func makeFile(
        millimeters: Float,
        format: StudioExport = .usdz,
        previewOnly: Bool = false
    )
        async throws -> URL
    {
        guard let image else { throw DrawingUSDZ.Failure.rendering }
        let name = String(model.safeProjectName.prefix(50))
        let meters = millimeters / 1000
        var settings = previewSettings
        if session.rigged && !previewOnly { settings.clip = session.clip }
        let options = settings
        let work = Task.detached(priority: .userInitiated) {
            let source = try DrawingUSDZ.make(
                image,
                depth: meters,
                name: name,
                settings: options,
                sourceFiles: format.usesSourceFiles
            )
            return try await format.convert(source, name: name)
        }
        return try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
    }

    @ViewBuilder
    private func exportButton(_ format: StudioExport) -> some View {
        if format.supported {
            Button {
                Task { await present(.file(format)) }
            } label: {
                Text(
                    verbatim: format.rawValue.uppercased()
                        + (format.bundled ? "  ·  ZIP" : "")
                )
            }
        }
    }

    private enum Destination: Equatable {
        case preview, photo, game, kit
        case file(StudioExport)
    }

    private func present(_ destination: Destination) async {
        guard !exporting else { return }
        exporting = true
        failure = nil
        defer { exporting = false }
        do {
            switch destination {
            case .game, .kit:
                playing = false
                let clip = session.rigged ? session.clip : nil
                let url = try await makeFile(millimeters: session.depth)
                let archive = destination == .kit
                let result = try await Task.detached(priority: .userInitiated) {
                    try StudioGameKit.prepare(
                        model: url,
                        clip: clip,
                        archive: archive
                    )
                }.value
                if archive {
                    shareURL = result
                } else {
                    previewRoot.children.removeAll()
                    entity = nil
                    overlay = nil
                    materials.removeAll()
                    gameFolder = result
                }
            case .preview:
                previewURL = try await makeFile(millimeters: session.depth)
            case .photo:
                playing = false
                photoURL = try await makeFile(millimeters: session.depth)
            case .file(let format):
                shareURL = try await makeFile(
                    millimeters: session.depth,
                    format: format
                )
            }
        } catch {
            failure = "Could not export the 3D model."
        }
    }
}
