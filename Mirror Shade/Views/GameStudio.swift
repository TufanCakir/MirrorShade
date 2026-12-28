import SwiftUI

extension SkinStyle {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .inferno: "Inferno"
        case .frost: "Frost"
        case .toxic: "Toxic"
        case .cosmic: "Cosmic"
        case .golden: "Golden"
        case .diamond: "Diamond skin"
        case .ghost: "Ghost"
        case .shadow: "Shadow"
        case .cyber: "Cyber"
        case .rainbow: "Rainbow"
        case .zombie: "Zombie"
        case .halloween: "Halloween"
        }
    }
}

extension Rarity {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .common: "Common"
        case .uncommon: "Uncommon"
        case .rare: "Rare"
        case .epic: "Epic"
        case .legendary: "Legendary"
        case .mythic: "Mythic"
        case .secret: "Secret"
        }
    }
}

extension StudioMode {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .skins: "Skin generator"
        case .particles: "Animated particles"
        case .rig: "Bone animation"
        case .animation: "Animation templates"
        case .variants: "Sprite variants"
        case .shadow: "Cast shadow"
        case .tiles: "Seamless tiles"
        case .hitboxes: "Hitboxes"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .skins: "tshirt"
        case .particles: "sparkles"
        case .rig: "point.3.connected.trianglepath.dotted"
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
    @State private var play = false
    @State private var useIK = false
    @State private var movingJoint: Int?
    @State private var joint = 1
    @State private var renamingBone = false
    @State private var boneNameDraft = ""
    @State private var proposed = false

    private var boxes: [SpriteHitbox] {
        (model.frames[model.currentFrameIndex].hitboxes ?? []).filter {
            $0.side == model.side
        }
    }

    private var previewSettings: StudioOptions {
        var value = options
        value.rig.boneNames = nil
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
                        .onAppear {
                            if let rig = model.frames[model.currentFrameIndex]
                                .skeleton, (2...64).contains(rig.joints.count),
                                rig.boundSide == nil
                                    || rig.boundSide == model.side
                            {
                                options.rig = rig
                                proposed = rig.pendingSplit == true
                            }
                        }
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
                ToolbarItem(placement: .topBarLeading) {
                    Button("Playground", systemImage: "gamecontroller.fill") {
                        play = true
                    }
                    .disabled(job != nil)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.disabled(job != nil)
                }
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
            .fullScreenCover(isPresented: $play) {
                SpritePlayground(model: model)
            }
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
                    if options.mode == .rig && options.rig.deformation == .free
                    {
                        cageHandles(geo.size)
                    } else if options.mode == .rig || options.mode == .particles
                    {
                        handles(geo.size)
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
        case .skins:
            Picker("Skin", selection: $options.skin) {
                ForEach(SkinStyle.allCases, id: \.self) {
                    Text($0.title).tag($0)
                }
            }
            Picker("Rarity", selection: $options.rarity) {
                ForEach(Rarity.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            slider("Strength", $options.strength)
        case .particles, .rig:
            if options.mode == .particles {
                Picker("Particles", selection: $options.particle) {
                    Text("Fire").tag(ParticleStyle.fire)
                    Text("Smoke").tag(ParticleStyle.smoke)
                    Text("Magic").tag(ParticleStyle.magic)
                    Text("Ice").tag(ParticleStyle.ice)
                }.pickerStyle(.segmented)
                Text("Drag the emitter on the preview.")
                slider("Strength", $options.strength)
            } else {
                rigControls
            }
            Stepper(
                "Frames: \(options.count)",
                value: $options.count,
                in: 3...24
            )
            slider("Preview position", $options.phase)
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

    private var rigControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Mesh deformation", selection: $options.rig.deformation) {
                Text("Automatic").tag(RigDeformation?.none)
                Text("Rigid").tag(Optional(RigDeformation.rigid))
                Text("Weighted").tag(Optional(RigDeformation.weighted))
                Text("Elastic").tag(Optional(RigDeformation.elastic))
                Text("Curved").tag(Optional(RigDeformation.curved))
                Text("Free deformation").tag(Optional(RigDeformation.free))
            }
            .onChange(of: options.rig.deformation) {
                movingJoint = nil
                options.phase = 0.25
            }
            if options.rig.deformation == .free {
                Text("Drag the grid points to shape the pose.").font(.caption)
                Button("Reset grid") { options.rig.cage = nil }
            } else {
                boneControls
            }
            Button("Save rig") {
                options.rig.boundSide = model.side
                options.rig.pendingSplit = proposed
                model.frames[model.currentFrameIndex].skeleton = options.rig
                model.scheduleAutosave()
                dismiss()
            }
        }
        .buttonStyle(.bordered)
    }

    private func boneLabel(_ index: Int) -> Text {
        if let name = options.rig.boneName(index) {
            return Text(verbatim: name)
        }
        if let parts = options.rig.bindings, parts.indices.contains(index),
            let part = parts[index]
        {
            return Text(part.displayTitle)
        }
        return Text("Joint \(index + 1)")
    }

    private var boneControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if options.rig.deformation == .elastic {
                slider(
                    "Stretch",
                    Binding(
                        get: { options.rig.stretch ?? 0.18 },
                        set: { options.rig.stretch = $0 }
                    ),
                    maximum: 0.45
                )
            }
            Toggle("Pose by dragging (IK)", isOn: $useIK)
                .onChange(of: useIK) { options.phase = useIK ? 0.25 : 0 }
            Button("Suggest joints", systemImage: "figure.arms.open") {
                let engine = model.studioEngine(options, preview: true)
                job = Task {
                    defer { job = nil }
                    do {
                        let rig = try await engine.suggestedRig()
                        try Task.checkCancellation()
                        var suggestion = rig
                        suggestion.deformation = options.rig.deformation
                        suggestion.stretch = options.rig.stretch
                        suggestion.cage = options.rig.cage
                        options.rig = suggestion
                        useIK = false
                        options.phase = 0
                        joint = 1
                        proposed = true
                    } catch {
                        if !Task.isCancelled {
                            self.error = "Draw on a visible layer first."
                        }
                    }
                }
            }
            Text("Tap a joint to select it. Drag to correct its position.")
                .font(.caption)
            HStack {
                Picker("Joint", selection: $joint) {
                    ForEach(options.rig.joints.indices, id: \.self) { i in
                        boneLabel(i).tag(i)
                    }
                }
                .lineLimit(1)
                Button("Rename bone", systemImage: "pencil") {
                    boneNameDraft = options.rig.boneName(joint) ?? ""
                    renamingBone = true
                }
                .labelStyle(.iconOnly)
            }
            .alert("Rename bone", isPresented: $renamingBone) {
                TextField("Name", text: $boneNameDraft)
                Button("Save") {
                    options.rig.renameBone(joint, to: boneNameDraft)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "Leave the name empty to restore the default. Save the rig to keep your changes."
                )
            }
            HStack {
                Button("Add bone", systemImage: "plus") {
                    options.rig.addChild(to: joint)
                    joint = options.rig.joints.count - 1
                    options.phase = 0
                }
                .disabled(options.rig.joints.count >= 64)
                Button("Remove last bone", systemImage: "minus") {
                    options.rig.removeLastBone()
                    joint = min(joint, options.rig.joints.count - 1)
                }
                .disabled(options.rig.joints.count <= (proposed ? 20 : 2))
            }
            if options.rig.parents == nil {
                Text("Drag the three joints to place two linked bones.").font(
                    .caption
                )
                jointSlider("Parent rotation", $options.rig.upper)
                jointSlider("Child rotation", $options.rig.lower)
            }
            if joint > 0 {
                if options.rig.parents != nil {
                    jointSlider(
                        "Bone rotation",
                        Binding(
                            get: { options.rig.angle(joint) },
                            set: { value in
                                options.rig.normalize()
                                options.rig.angles?[joint] = value
                            }
                        )
                    )
                }
                if !proposed {
                    Picker(
                        "Layer",
                        selection: Binding<LayerKind?>(
                            get: {
                                guard let bindings = options.rig.bindings,
                                    bindings.indices.contains(joint),
                                    let layer = bindings[joint],
                                    model.editorLayers.contains(layer)
                                else { return nil }
                                return layer
                            },
                            set: { layer in
                                options.rig.normalize()
                                if let layer,
                                    let old = options.rig.bindings?.firstIndex(
                                        of: layer
                                    )
                                {
                                    options.rig.bindings?[old] = nil
                                }
                                options.rig.bindings?[joint] = layer
                            }
                        )
                    ) {
                        Text("Unbound").tag(LayerKind?.none)
                        ForEach(model.editorLayers) { layer in
                            Text(layer.displayTitle).tag(Optional(layer))
                        }
                    }
                }
            }
            if !options.rig.hasBindings
                || [.weighted, .elastic, .curved].contains(
                    options.rig.deformation
                )
            {
                slider("Influence radius", $options.rig.radius, maximum: 0.6)
            }
            if proposed {
                Text(
                    "For front-facing figures. Splitting creates a new frame and clears undo history."
                )
                .font(.caption)
                Button(
                    "Split into part layers",
                    systemImage: "square.stack.3d.up"
                ) {
                    splitCharacter()
                }
                .buttonStyle(.borderedProminent)
                .disabled(
                    !model.visibleLayers.isDisjoint(with: model.locked)
                        || !model.locked.isDisjoint(with: LayerKind.parts)
                        || model.strokes.contains {
                            $0.side == model.side
                                && LayerKind.parts.contains($0.layer)
                                && !model.visibleLayers.contains($0.layer)
                        }
                )
            }

        }
        .buttonStyle(.bordered)
    }

    private func splitCharacter() {
        let engine = model.studioEngine(options, preview: false)
        job = Task {
            defer { job = nil }
            do {
                let parts = try await engine.splitParts()
                try Task.checkCancellation()
                guard !parts.isEmpty else {
                    throw GameStudioEngine.StudioError.empty
                }
                let kept = model.strokes.filter {
                    $0.side != model.side
                        || !model.visibleLayers.contains($0.layer)
                }
                model.addFrame(duplicate: true)
                model.strokes = kept + parts
                options.rig.pendingSplit = false
                model.visibleLayers.formUnion(parts.map(\.layer))
                model.frames[model.currentFrameIndex].skeleton = options.rig
                model.syncCurrentFrame()
                model.layer = parts.first?.layer ?? .sketch
                model.showLayerStrip = true
                model.scheduleAutosave()
                dismiss()
            } catch {
                if !Task.isCancelled {
                    self.error = "Could not render the artwork."
                }
            }
        }
    }

    private func jointSlider(
        _ title: LocalizedStringKey,
        _ angle: Binding<Double>
    ) -> some View {
        VStack {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(angle.wrappedValue))°")
            }
            Slider(value: angle, in: -90...90).accessibilityLabel(Text(title))
        }
    }

    private func cageHandles(_ size: CGSize) -> some View {
        let controls = options.rig.controlPoints
        let neutral = SpriteRig.neutralCage
        let t = sin(options.phase * 2 * .pi)
        let points = controls.indices.map { i in
            let x = neutral[i].x + (controls[i].x - neutral[i].x) * t
            let y = neutral[i].y + (controls[i].y - neutral[i].y) * t
            return CGPoint(x: x * size.width, y: y * size.height)
        }
        return Canvas { context, _ in
            var lines = Path()
            for i in points.indices {
                for j in [i + 1, i + 5]
                where j < 25 && (j == i + 5 || i % 5 < 4) {
                    lines.move(to: points[i])
                    lines.addLine(to: points[j])
                }
            }
            context.stroke(
                lines,
                with: .color(.cyan.opacity(0.7)),
                lineWidth: 1
            )
            for point in points {
                let pin = Path(
                    ellipseIn: CGRect(
                        x: point.x - 6,
                        y: point.y - 6,
                        width: 12,
                        height: 12
                    )
                )
                context.fill(pin, with: .color(.cyan))
                context.stroke(pin, with: .color(.black))
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 0).onChanged { value in
                if movingJoint == nil {
                    let q = value.startLocation
                    movingJoint = points.indices.min { a, b in
                        hypot(points[a].x - q.x, points[a].y - q.y)
                            < hypot(points[b].x - q.x, points[b].y - q.y)
                    }
                }
                guard let i = movingJoint, controls.indices.contains(i) else {
                    return
                }
                var updated = controls
                updated[i] = CGPoint(
                    x: min(1, max(0, value.location.x / max(1, size.width))),
                    y: min(1, max(0, value.location.y / max(1, size.height)))
                )
                options.rig.cage = updated
                options.phase = 0.25
            }.onEnded { _ in movingJoint = nil }
        )
    }

    private func handles(_ size: CGSize) -> some View {
        let pins =
            options.mode == .particles ? [options.emitter] : options.rig.joints
        let pose = options.rig.pose(size: size, phase: options.phase)
        let points = pins.enumerated().map { index, pin in
            let p = CGPoint(x: pin.x * size.width, y: pin.y * size.height)
            return options.mode == .rig ? p.applying(pose[index]) : p
        }
        return Canvas { context, _ in
            var line = Path()
            for i in points.indices.dropFirst() {
                line.move(to: points[options.rig.parent(i)])
                line.addLine(to: points[i])
            }
            context.stroke(line, with: .color(.black), lineWidth: 5)
            context.stroke(line, with: .color(.cyan), lineWidth: 2)
            for (index, point) in points.enumerated() {
                let pin = Path(
                    ellipseIn: CGRect(
                        x: point.x - 8,
                        y: point.y - 8,
                        width: 16,
                        height: 16
                    )
                )
                context.fill(
                    pin,
                    with: .color(index == joint ? .orange : .cyan)
                )
                context.stroke(pin, with: .color(.black), lineWidth: 2)
            }
        }
        .overlay {
            if options.mode == .rig, points.indices.contains(joint),
                let name = options.rig.boneName(joint)
            {
                let point = points[joint]
                let halfWidth = min(78, size.width / 2)
                Text(verbatim: name)
                    .font(.caption.bold())
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.8), in: Capsule())
                    .frame(maxWidth: halfWidth * 2)
                    .position(
                        x: min(size.width - halfWidth, max(halfWidth, point.x)),
                        y: point.y < 42 ? point.y + 26 : point.y - 26
                    )
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 0).onChanged { value in
                let pos = CGPoint(
                    x: min(1, max(0, value.location.x / max(1, size.width))),
                    y: min(1, max(0, value.location.y / max(1, size.height)))
                )
                if options.mode == .particles {
                    options.emitter = pos
                    return
                }
                if movingJoint == nil {
                    let q = value.startLocation
                    movingJoint = points.indices.min { a, b in
                        hypot(points[a].x - q.x, points[a].y - q.y)
                            < hypot(points[b].x - q.x, points[b].y - q.y)
                    }
                }
                if let i = movingJoint, options.rig.joints.indices.contains(i) {
                    joint = i
                    if hypot(value.translation.width, value.translation.height)
                        > 2
                    {
                        if useIK {
                            options.phase = 0.25
                            options.rig.reach(
                                i,
                                target: value.location,
                                size: size
                            )
                        } else {
                            options.rig.joints[i] = pos
                            options.phase = 0
                        }
                    }
                }
            }.onEnded { _ in movingJoint = nil }
        )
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
