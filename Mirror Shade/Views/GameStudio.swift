import SwiftUI

extension StudioMode {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .animation: "Animation templates"
        case .variants: "Sprite variants"
        case .shadow: "Cast shadow"
        case .tiles: "Seamless tiles"
        case .hitboxes: "Hitboxes"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .animation: "figure.run"
        case .variants: "paintpalette"
        case .shadow: "sun.max"
        case .tiles: "square.grid.3x3"
        case .hitboxes: "viewfinder"
        }
    }
}

extension SpriteMotion {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .idle: "Idle"
        case .walk: "Walk"
        case .run: "Run"
        case .jump: "Jump"
        case .attack: "Attack"
        }
    }
}

struct GameStudio: View {
    let model: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var options = StudioOptions()
    @State private var previews: [UIImage] = []
    @State private var job: Task<Void, Never>?
    @State private var error: LocalizedStringKey?
    @State private var draft: CGRect?
    @State private var role = "body"
    @State private var file: EditorViewModel.ShareRequest?
    @State private var empty = false

    private var boxes: [SpriteHitbox] {
        (model.frames[model.currentFrameIndex].hitboxes ?? []).filter {
            $0.side == model.side
        }
    }

    private var previewSettings: StudioOptions {
        var value = options
        if value.mode == .variants { value.phase = 0 }
        return value
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Game tools", selection: $options.mode) {
                        ForEach(StudioMode.allCases, id: \.self) { mode in
                            Label(mode.title, systemImage: mode.symbol).tag(
                                mode
                            )
                        }
                    }
                    .pickerStyle(.menu)
                    .font(.headline)
                    previewArea
                    if empty {
                        Text("Draw on a visible layer first.")
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        settings
                        if options.mode != .hitboxes {
                            Text(
                                "Creates new frames from the visible layers on this side. The original stays unchanged. This clears undo history."
                            )
                            .font(.caption).foregroundStyle(.secondary)
                            if !model.visibleLayers.isDisjoint(
                                with: model.locked
                            )
                                || model.visibleLayers.isDisjoint(with: [
                                    .image, .sketch, .base,
                                ])
                            {
                                Text(
                                    "Unlock visible layers and show a base, sketch or image layer."
                                )
                            } else {
                                Button {
                                    generate()
                                } label: {
                                    Text("Create frames").frame(
                                        maxWidth: .infinity
                                    )
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(empty || previews.isEmpty)
                            }
                        }
                    }
                    .padding()
                    .background(
                        .regularMaterial,
                        in: RoundedRectangle(cornerRadius: 18)
                    )
                }
                .padding()
                .disabled(job != nil)
                .scrollDisabled(options.mode == .hitboxes && draft != nil)
            }
            .navigationTitle("Game tools")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { dismiss() }.disabled(job != nil)
            }
            .overlay {
                if job != nil {
                    VStack {
                        ProgressView()
                        Button("Cancel") { job?.cancel() }
                    }
                    .padding(28)
                    .background(
                        .regularMaterial,
                        in: RoundedRectangle(cornerRadius: 18)
                    )
                }
            }
            .interactiveDismissDisabled(job != nil)
            .task(id: previewSettings) {
                let snapshot = previewSettings
                do {
                    try await Task.sleep(for: .milliseconds(65))
                    let renderer = model.studioEngine(snapshot, preview: true)
                    let data = try await renderer.render(preview: true)
                    try Task.checkCancellation()
                    previews = data.compactMap { UIImage(data: $0) }
                    empty = false
                } catch is CancellationError {
                    return
                } catch GameStudioEngine.StudioError.empty {
                    previews = []
                    empty = true
                } catch {
                    self.error = "Could not render the artwork."
                }
            }
            .onDisappear { job?.cancel() }
            .sheet(item: $file) { ActivityView(items: $0.urls) }
            .alert(
                error ?? "Could not render the artwork.",
                isPresented: Binding(
                    get: { error != nil },
                    set: { if !$0 { error = nil } }
                )
            ) { Button("OK") { error = nil } }
        }
        .tint(MirrorShadeTheme.highlight)
        .preferredColorScheme(.dark)
    }

    private var previewArea: some View {
        let ratio = CGFloat(model.canvasWidth) / CGFloat(model.canvasHeight)
        return Color.clear.aspectRatio(ratio, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    Checkerboard()
                    if !previews.isEmpty {
                        let count = options.mode == .tiles ? 3 : 1
                        let w = geo.size.width / CGFloat(count)
                        let h = geo.size.height / CGFloat(count)
                        ForEach(0..<(count * count), id: \.self) { i in
                            Image(uiImage: previews[i % previews.count])
                                .resizable().interpolation(.none)
                                .frame(width: w, height: h)
                                .offset(
                                    x: CGFloat(i % count) * w,
                                    y: CGFloat(i / count) * h
                                )
                        }
                    }
                    if options.mode == .hitboxes {
                        Canvas { context, size in
                            func draw(_ rect: CGRect, color: Color) {
                                let path = Path(
                                    rect.applying(
                                        CGAffineTransform(
                                            scaleX: size.width,
                                            y: size.height
                                        )
                                    )
                                )
                                context.fill(
                                    path,
                                    with: .color(color.opacity(0.23))
                                )
                                context.stroke(
                                    path,
                                    with: .color(color),
                                    lineWidth: 2
                                )
                            }
                            for box in boxes {
                                draw(
                                    box.rect,
                                    color: box.role == "body" ? .blue : .red
                                )
                            }
                            if let draft { draw(draft, color: .yellow) }
                        }
                        .contentShape(Rectangle())
                        .highPriorityGesture(boxGesture(size: geo.size))
                    }
                }
            }
            .frame(maxHeight: 340)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func boxGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                func unit(_ p: CGPoint) -> CGPoint {
                    CGPoint(
                        x: min(1, max(0, p.x / max(1, size.width))),
                        y: min(1, max(0, p.y / max(1, size.height)))
                    )
                }
                let a = unit(value.startLocation)
                let b = unit(value.location)
                draft =
                    CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)
                    .standardized
            }
            .onEnded { _ in
                defer { draft = nil }
                guard let draft, draft.width > 0, draft.height > 0 else {
                    return
                }
                let index = model.currentFrameIndex
                var all = model.frames[index].hitboxes ?? []
                all.append(
                    SpriteHitbox(side: model.side, rect: draft, role: role)
                )
                model.frames[index].hitboxes = all
            }
    }

    @ViewBuilder private var settings: some View {
        switch options.mode {
        case .animation:
            Picker("Motion", selection: $options.motion) {
                ForEach(SpriteMotion.allCases, id: \.self) { motion in
                    Text(motion.title).tag(motion)
                }
            }
            .pickerStyle(.segmented)
            Stepper(
                "Frames: \(options.count)",
                value: $options.count,
                in: 3...24
            )
            slider("Strength", $options.strength)
            slider("Preview position", $options.phase)
        case .variants:
            Stepper(
                "Variants: \(options.variants)",
                value: $options.variants,
                in: 2...12
            )
            slider("Starting hue", $options.hue, degrees: true)
        case .shadow:
            slider("Light direction", $options.angle, degrees: true)
            slider("Shadow distance", $options.distance, maximum: 0.3)
            slider("Opacity", $options.strength)
        case .tiles:
            Stepper(
                "Variants: \(options.tileCount)",
                value: $options.tileCount,
                in: 1...9
            )
            Text(
                "The preview combines tiles in a 3 × 3 grid. All variants share matching edges."
            )
            slider("Edge blending", $options.seam, maximum: 0.5)
        case .hitboxes:
            Picker("Hitbox type", selection: $role) {
                Text("Body").tag("body")
                Text("Attack").tag("attack")
            }
            .pickerStyle(.segmented)
            Text(
                "Drag on the preview to add a box. JSON includes all frames on this side in pixels from the top left."
            )
            .font(.caption)
            ForEach(Array(boxes.enumerated()), id: \.element.id) { index, box in
                HStack {
                    Text(
                        box.role == "body"
                            ? LocalizedStringKey("Body")
                            : LocalizedStringKey("Attack")
                    )
                    Text("\(index + 1)")
                    Spacer()
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        model.frames[model.currentFrameIndex].hitboxes?
                            .removeAll { $0.id == box.id }
                    }.labelStyle(.iconOnly)
                }
            }
            Button(
                "Export hitboxes as JSON",
                systemImage: "square.and.arrow.up"
            ) {
                do {
                    file = EditorViewModel.ShareRequest(urls: [
                        try model.hitboxFile()
                    ])
                } catch { self.error = "Could not export hitboxes." }
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func slider(
        _ label: LocalizedStringKey,
        _ value: Binding<Double>,
        maximum: Double = 1,
        degrees: Bool = false
    ) -> some View {
        VStack {
            HStack {
                Text(label)
                Spacer()
                if degrees {
                    Text("\(Int(value.wrappedValue))°")
                } else {
                    Text(
                        value.wrappedValue,
                        format: .percent.precision(.fractionLength(0))
                    )
                }
            }
            Slider(value: value, in: 0...(degrees ? 360 : maximum))
                .accessibilityLabel(Text(label))
        }
    }

    private func generate() {
        let snapshot = options
        let renderer = model.studioEngine(snapshot, preview: false)
        job = Task {
            defer { job = nil }
            do {
                let images = try await renderer.render(preview: false)
                try Task.checkCancellation()
                model.insertStudioFrames(images, options: snapshot)
                dismiss()
            } catch is CancellationError {
                return
            } catch {
                self.error = "Could not render the artwork."
            }
        }
    }
}
