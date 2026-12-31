import RealityKit
import SwiftUI

@available(iOS 18.0, *)
struct DrawingStudio: View {
    let model: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var inflate = false
    @State private var depth: Float = 12
    @State private var entity: Entity?
    @State private var image: CGImage?
    @State private var failure: LocalizedStringKey?
    @State private var shareURL: URL?
    @State private var exporting = false
    @State private var angle = CGSize(width: -0.4, height: 0.2)
    @GestureState private var drag = CGSize.zero

    var body: some View {
        NavigationStack {
            VStack {
                Picker("3D Shape", selection: $inflate) {
                    Text("Extrude").tag(false)
                    Text("Inflate").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .disabled(exporting)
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
                        content.add(entity)
                    } update: { _ in
                        entity.scale.z = depth / 12
                        let yaw = Float(angle.width + drag.width / 120)
                        let pitch = Float(angle.height + drag.height / 120)
                        entity.orientation =
                            simd_quatf(angle: pitch, axis: [1, 0, 0])
                            * simd_quatf(angle: yaw, axis: [0, 1, 0])
                    }
                    .id(entity.id)
                    .gesture(
                        DragGesture().updating($drag) { value, state, _ in
                            state = value.translation
                        }.onEnded { value in
                            angle.width += value.translation.width / 120
                            angle.height += value.translation.height / 120
                        }
                    )
                    VStack {
                        Text("Depth: \(Int(depth)) mm")
                        Slider(value: $depth, in: 1...60, step: 1) {
                            Text("Depth")
                        }
                        Button(
                            "Export USDZ",
                            systemImage: "square.and.arrow.up"
                        ) {
                            Task { await export() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .disabled(exporting)
                    .padding()
                } else if failure == nil {
                    ProgressView()
                }
                if let failure {
                    Text(failure).multilineTextAlignment(.center).padding()
                }
            }
            .navigationTitle("3D Studio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { dismiss() }
            }
            .sheet(
                isPresented: Binding(
                    get: { shareURL != nil },
                    set: { if !$0 { shareURL = nil } }
                )
            ) {
                if let shareURL { ActivityView(items: [shareURL]) }
            }
            .task(id: inflate) { await prepare() }
        }
    }

    private func prepare() async {
        entity = nil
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
            root.addChild(drawing)
            try Task.checkCancellation()
            entity = root
        } catch DrawingUSDZ.Failure.empty {
            guard !Task.isCancelled else { return }
            failure =
                "Draw a visible shape on this side first. Very thin lines may need a thicker brush."
        } catch {
            guard !Task.isCancelled else { return }
            failure = "Could not load the 3D preview."
        }
    }

    private func makeFile(millimeters: Float) async throws -> URL {
        guard let image else { throw DrawingUSDZ.Failure.rendering }
        let name = String(model.safeProjectName.prefix(50))
        let meters = millimeters / 1000
        let inflated = inflate
        let work = Task.detached(priority: .userInitiated) {
            try DrawingUSDZ.make(
                image,
                depth: meters,
                name: name,
                inflate: inflated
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
            shareURL = try await makeFile(millimeters: depth)
        } catch {
            failure = "Could not export the 3D model."
        }
    }
}
