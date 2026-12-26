import SwiftUI

struct AnimationTimeline: View {
    @Bindable var model: EditorViewModel
    @State private var showTweening = false
    @State private var tweenCount = 8

    private var selectedIndex: Int {
        model.previewIndex ?? model.currentFrameIndex
    }

    var body: some View {
        HStack(spacing: 2) {
            Button {
                model.togglePlayback()
            } label: {
                icon(model.isPlaying ? "pause.fill" : "play.fill", active: true)
            }
            .accessibilityLabel(model.isPlaying ? Text("Pause") : Text("Play"))

            frames
            Button {
                model.addFrame(duplicate: false)
            } label: {
                icon("plus", active: false)
            }
            .accessibilityLabel("Add frame")
            options
        }
        .sheet(isPresented: $showTweening) {
            NavigationStack {
                Form {
                    if let progress = model.tweenProgress {
                        ProgressView(
                            value: Double(progress),
                            total: Double(tweenCount)
                        )
                        Button("Cancel") { model.tweenTask?.cancel() }
                    } else {
                        Section {
                            Stepper(
                                "In-between frames: \(tweenCount)",
                                value: $tweenCount,
                                in: 1...60
                            )
                            Button("Generate in-between frames") {
                                model.generateTweens(tweenCount)
                            }
                            .disabled(model.tweenPlan == nil)
                        } footer: {
                            Text(
                                "Duplicate a frame, then warp the active layer on the copy. New frames are inserted between the two frames. This clears undo history."
                            )
                        }
                    }
                }
                .navigationTitle("Tweening")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if model.tweenProgress == nil {
                        Button("Done") { showTweening = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
            .interactiveDismissDisabled(model.tweenProgress != nil)
            .onChange(of: model.tweenProgress) { old, new in
                if old != nil && new == nil { showTweening = false }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(MirrorShadeTheme.text)
        .padding(4)
        .background(
            MirrorShadeTheme.panel,
            in: RoundedRectangle(cornerRadius: 12)
        )
    }

    private var frames: some View {
        let items = model.syncedFrames
        return ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 3) {
                    ForEach(Array(items.enumerated()), id: \.element.id) {
                        index,
                        frame in
                        thumbnail(frame, index: index).id(frame.id)
                    }
                }
            }
            .frame(height: 44)
            .onChange(
                of: items.indices.contains(selectedIndex)
                    ? items[selectedIndex].id : nil,
                initial: true
            ) { _, id in
                if let id { reader.scrollTo(id) }
            }
        }
    }

    private var options: some View {
        Menu {
            Button("Duplicate frame", systemImage: "doc.on.doc") {
                model.addFrame(duplicate: true)
            }
            Button(
                "Generate in-between frames",
                systemImage: "square.stack.3d.forward.dottedline"
            ) {
                showTweening = true
            }
            Toggle(
                "Onion skin",
                systemImage: "square.2.layers.3d",
                isOn: $model.onionFrame
            )
            Picker("FPS", selection: $model.fps) {
                ForEach(1...24, id: \.self) { n in
                    Text("\(n) FPS").tag(Double(n))
                }
            }
            .pickerStyle(.menu)
            Divider()
            Button("Delete frame", systemImage: "trash", role: .destructive) {
                model.deleteFrame()
            }
            .disabled(model.frames.count <= 1)
        } label: {
            VStack(spacing: 2) {
                Image(
                    systemName: model.onionFrame
                        ? "square.2.layers.3d" : "ellipsis"
                )
                .foregroundStyle(
                    model.onionFrame
                        ? MirrorShadeTheme.highlight : MirrorShadeTheme.text
                )
                Text("\(Int(model.fps)) FPS").font(.caption2.monospacedDigit())
            }
            .frame(minWidth: 48, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Timeline options")
        .accessibilityValue("\(Int(model.fps)) FPS")
    }

    private func thumbnail(_ frame: AnimationFrame, index: Int) -> some View {
        let strokes = model.fillPreview[index] ?? frame.strokes
        let side = model.side
        let visible = model.visibleLayers
        let selected = index == selectedIndex
        let shape = RoundedRectangle(cornerRadius: 7)

        return Button {
            model.selectFrame(index)
        } label: {
            Canvas { context, size in
                for stroke in strokes
                where stroke.side == side && visible.contains(stroke.layer) {
                    CanvasRenderer.render(stroke, in: context, size: size)
                }
            }
            .frame(width: 44, height: 38)
            .background(Color(white: 0.92))
            .overlay(alignment: .bottomLeading) {
                Text(verbatim: String(index + 1))
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 4)
                    .background(.black.opacity(0.7), in: Capsule())
                    .padding(3)
            }
            .overlay(alignment: .topTrailing) {
                if let tag = model.tag(for: frame) {
                    Circle().fill(tag.color).frame(width: 8, height: 8)
                        .overlay(Circle().stroke(.black.opacity(0.35)))
                        .padding(4)
                }
            }
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(
                    selected
                        ? MirrorShadeTheme.accent : Color.white.opacity(0.2),
                    lineWidth: selected ? 2 : 1
                )
            )
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Frame \(index + 1)")
        .accessibilityValue(Text(verbatim: model.tag(for: frame)?.name ?? ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .contextMenu {
            ForEach(model.tags) { tag in
                Button(
                    tag.name,
                    systemImage: frame.tagID == tag.id ? "checkmark" : "tag"
                ) {
                    model.assignTag(tag.id, toFrameAt: index)
                }
            }
            Divider()
            Button("No tag", systemImage: "tag.slash") {
                model.assignTag(nil, toFrameAt: index)
            }
        }
    }

    private func icon(_ symbol: String, active: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .frame(width: 36, height: 36)
            .background(
                active ? MirrorShadeTheme.accent : MirrorShadeTheme.button,
                in: RoundedRectangle(cornerRadius: 9)
            )
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}
