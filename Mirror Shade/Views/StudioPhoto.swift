import RealityKit
import SwiftUI

@available(iOS 18.0, *)
struct StudioPhoto: View {
    let url: URL
    @State var angle: CGSize
    var clip: StudioRig?
    var frame = 0
    @Environment(\.dismiss) private var dismiss
    @State private var stage: PhotoStage?
    @State private var background = Color(red: 0.18, green: 0.12, blue: 0.32)
    @State private var light = 1200.0
    @State private var zoom: Float = 1
    @State private var ratio = 1.0
    private var ready: Bool { stage != nil }
    @State private var capturing = false
    @State private var shot: UIImage?
    @State private var failed = false
    @GestureState private var rotation = CGSize.zero

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button("Done") { dismiss() }
                Spacer()
                Text("Photo Studio").font(.headline)
                Spacer()
                Button(
                    "Share image",
                    systemImage: "camera.fill",
                    action: capture
                )
                .labelStyle(.iconOnly)
                .disabled(!ready || capturing)
                .frame(width: 44, height: 44)
            }
            Group {
                if let stage {
                    PhotoSurface(
                        stage: stage,
                        background: background,
                        light: Float(light),
                        zoom: zoom,
                        angle: CGSize(
                            width: angle.width + rotation.width,
                            height: angle.height + rotation.height
                        )
                    )
                    .aspectRatio(ratio, contentMode: .fit)
                    .clipped()
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture().updating($rotation) { value, state, _ in
                            state = CGSize(
                                width: value.translation.width / 120,
                                height: value.translation.height / 120
                            )
                        }.onEnded { value in
                            angle.width += value.translation.width / 120
                            angle.height += value.translation.height / 120
                        }
                    )
                    .overlay { if capturing { ProgressView() } }
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack {
                ColorPicker(
                    "Background",
                    selection: $background,
                    supportsOpacity: false
                )
                .labelsHidden()
                Picker("Format", selection: $ratio) {
                    Text(verbatim: "1:1").tag(1.0)
                    Text(verbatim: "4:5").tag(0.8)
                    Text(verbatim: "9:16").tag(9.0 / 16)
                    Text(verbatim: "16:9").tag(16.0 / 9)
                }
                .pickerStyle(.segmented)
            }
            HStack {
                Image(systemName: "sun.max")
                Slider(value: $light, in: 0...4000) { Text("Lighting") }
                Image(systemName: "magnifyingglass")
                Slider(value: $zoom, in: 0.3...2.5) { Text("Zoom") }
            }
        }
        .padding(.horizontal)
        .background(MirrorShadeTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task {
            guard stage == nil else { return }
            do {
                let scene = PhotoStage()
                try await scene.load(url, clip: clip, frame: frame)
                try Task.checkCancellation()
                stage = scene
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .sheet(
            isPresented: Binding(
                get: { shot != nil },
                set: { if !$0 { shot = nil } }
            )
        ) {
            if let shot { ActivityView(items: [shot]) }
        }
        .alert("Could not create the photo.", isPresented: $failed) {
            Button("OK") { if !ready { dismiss() } }
        }
    }

    private func capture() {
        guard let stage, !capturing else { return }
        capturing = true
        stage.view.snapshot(saveToHDR: false) { image in
            capturing = false
            if let image { shot = image } else { failed = true }
        }
    }
}

@MainActor
private final class PhotoStage {
    let view = ARView(
        frame: .zero,
        cameraMode: .nonAR,
        automaticallyConfigureSession: false
    )
    let subject = Entity()
    let light = DirectionalLight()

    @available(iOS 18.0, *)
    func load(_ url: URL, clip: StudioRig?, frame: Int) async throws {
        let model = try await Entity(contentsOf: url)
        try Task.checkCancellation()
        if let clip,
            let mesh = model.findEntity(named: "Drawing") as? ModelEntity
        {
            clip.apply(to: mesh, frame: frame)
        }
        let bounds = model.visualBounds(relativeTo: nil)
        let size = max(
            bounds.extents.x,
            bounds.extents.y,
            bounds.extents.z,
            0.001
        )
        model.scale *= 0.2 / size
        model.position -= bounds.center * (0.2 / size)
        subject.addChild(model)
        let root = AnchorEntity(world: .zero)
        let camera = PerspectiveCamera()
        camera.look(at: .zero, from: [0, 0, 0.32], relativeTo: nil)
        light.look(at: .zero, from: [1, 2, 3], relativeTo: nil)
        root.addChild(camera)
        root.addChild(light)
        root.addChild(subject)
        view.scene.addAnchor(root)
    }
}

private struct PhotoSurface: UIViewRepresentable {
    let stage: PhotoStage
    let background: Color
    let light: Float
    let zoom: Float
    let angle: CGSize

    func makeUIView(context: Context) -> ARView { stage.view }

    func updateUIView(_ view: ARView, context: Context) {
        view.environment.background = .color(UIColor(background))
        stage.light.light.intensity = light
        stage.subject.scale = SIMD3(repeating: zoom)
        stage.subject.orientation =
            simd_quatf(angle: Float(angle.height), axis: [1, 0, 0])
            * simd_quatf(angle: Float(angle.width), axis: [0, 1, 0])
    }
}
