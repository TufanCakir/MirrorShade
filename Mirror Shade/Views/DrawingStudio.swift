import RealityKit
import SwiftUI

struct StudioSession {
    var settings = DrawingUSDZ.Settings()
    var wireframe = false
    var depth: Float = 12
    var angle = CGSize(width: -0.4, height: 0.2)
}

@available(iOS 18.0, *)
struct DrawingStudio: View {
    let model: EditorViewModel
    @Binding var session: StudioSession
    @State private var selectedTool: StudioTool?
    @State private var updating = true

    @State private var materials: [Entity.ID: [any RealityKit.Material]] = [:]
    @State private var entity: Entity?
    @State private var image: CGImage?
    @State private var failure: LocalizedStringKey?
    @State private var shareURL: URL?
    @State private var exporting = false
    @GestureState private var drag = CGSize.zero

    var body: some View {
        VStack(spacing: 6) {
            studioToolbar
            preview
                .clipShape(RoundedRectangle(cornerRadius: 10))
            StudioDock(session: $session, selection: $selectedTool)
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
        .task(id: session.settings) {
            await prepare()
        }
    }

    private var preview: some View {
        ZStack {
            if let entity {
                RealityView { content in
                    content.camera = .virtual
                    let camera = PerspectiveCamera()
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
                    content.add(entity)
                } update: { _ in
                    entity.scale.z = session.depth / 12
                    let yaw = Float(session.angle.width + drag.width / 120)
                    let pitch = Float(session.angle.height + drag.height / 120)
                    entity.orientation =
                        simd_quatf(angle: pitch, axis: [1, 0, 0])
                        * simd_quatf(angle: yaw, axis: [0, 1, 0])
                }
                .id(entity.id)
                .onChange(of: session.wireframe) { _, _ in
                    applyMaterials(entity)
                }
                .gesture(
                    DragGesture().updating($drag) { value, state, _ in
                        state = value.translation
                    }.onEnded { value in
                        session.angle.width += value.translation.width / 120
                        session.angle.height += value.translation.height / 120
                    }
                )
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

    private var studioToolbar: some View {
        HStack(spacing: 2) {
            Menu {
                Picker("3D Shape", selection: $session.settings.inflate) {
                    Label("Extrude", systemImage: "cube").tag(false)
                    Label("Inflate", systemImage: "circle.hexagongrid").tag(
                        true
                    )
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
            Menu {
                Picker(
                    "Mesh Resolution",
                    selection: $session.settings.resolution
                ) {
                    Text(verbatim: "128").tag(128)
                    Text(verbatim: "256").tag(256)
                }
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
                Text(session.settings.resolution, format: .number)
            )
            toolbarButton("Wireframe", "view.3d", active: session.wireframe) {
                session.wireframe.toggle()
            }
            toolbarButton("Reset view", "arrow.counterclockwise") {
                session.angle = StudioSession().angle
            }
            toolbarButton("Export USDZ", "square.and.arrow.up", active: true) {
                Task { await export() }
            }
            .disabled(updating || entity == nil)
            .overlay { if exporting { ProgressView() } }
        }
        .buttonStyle(.plain)
        .disabled(exporting)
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

    private func applyMaterials(_ node: Entity) {
        if var component = node.components[ModelComponent.self] {
            if session.wireframe {
                materials[node.id] = component.materials
                var material = UnlitMaterial(color: .cyan)
                material.triangleFillMode = .lines
                component.materials = component.materials.map { _ in material }
            } else if let original = materials.removeValue(forKey: node.id) {
                component.materials = original
            }
            node.components.set(component)
        }
        for child in node.children { applyMaterials(child) }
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
            let url = try await makeFile(millimeters: 12)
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
            if session.wireframe { applyMaterials(root) }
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

    private func makeFile(millimeters: Float) async throws -> URL {
        guard let image else { throw DrawingUSDZ.Failure.rendering }
        let name = String(model.safeProjectName.prefix(50))
        let meters = millimeters / 1000
        let options = session.settings
        let work = Task.detached(priority: .userInitiated) {
            try DrawingUSDZ.make(
                image,
                depth: meters,
                name: name,
                settings: options
            )
        }
        return try await withTaskCancellationHandler {
            try await work.value
        } onCancel: {
            work.cancel()
        }
    }

    private func export() async {
        exporting = true
        failure = nil
        defer { exporting = false }
        do {
            shareURL = try await makeFile(millimeters: session.depth)
        } catch {
            failure = "Could not export the 3D model."
        }
    }
}
