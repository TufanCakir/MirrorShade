import SwiftUI

struct AnimationTimeline: View {
    @Bindable var model: EditorViewModel

    var body: some View {
        HStack(spacing: 6) {
            Button {
                model.togglePlayback()
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 44, height: 44)
                    .background(
                        MirrorShadeTheme.accent,
                        in: RoundedRectangle(cornerRadius: 10)
                    )
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(
                        Array(model.syncedFrames.enumerated()),
                        id: \.element.id
                    ) { index, frame in
                        frameThumbnail(frame: frame, index: index)
                    }
                }
            }

            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    smallButton("plus") { model.addFrame(duplicate: false) }
                    smallButton("doc.on.doc") {
                        model.addFrame(duplicate: true)
                    }
                    smallButton("trash", disabled: model.frames.count <= 1) {
                        model.deleteFrame()
                    }
                }
                HStack(spacing: 4) {
                    Text("\(Int(model.fps)) FPS").font(
                        .system(size: 10, weight: .bold).monospacedDigit()
                    )
                    Stepper("", value: $model.fps, in: 1...24, step: 1)
                        .labelsHidden()
                        .scaleEffect(0.75)
                        .frame(width: 64, height: 24)
                    Button {
                        model.onionFrame.toggle()
                    } label: {
                        Image(systemName: "square.2.layers.3d")
                            .font(.system(size: 12))
                            .frame(width: 34, height: 32)
                            .background(
                                model.onionFrame
                                    ? MirrorShadeTheme.accent
                                    : MirrorShadeTheme.button,
                                in: RoundedRectangle(cornerRadius: 7)
                            )
                    }
                }
            }
        }
        .padding(6)
        .background(
            MirrorShadeTheme.panel,
            in: RoundedRectangle(cornerRadius: 14)
        )
    }

    private func smallButton(
        _ icon: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 38, height: 32)
                .background(
                    MirrorShadeTheme.button,
                    in: RoundedRectangle(cornerRadius: 7)
                )
                .opacity(disabled ? 0.35 : 1)
        }
        .disabled(disabled)
    }

    private func frameThumbnail(frame: AnimationFrame, index: Int) -> some View
    {
        let strokes = model.fillPreview[index] ?? frame.strokes
        let side = model.side
        let visible = model.visibleLayers
        return Button {
            model.selectFrame(index)
        } label: {
            VStack(spacing: 1) {
                Canvas { context, size in
                    context.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .color(Color(white: 0.92))
                    )
                    for stroke in strokes
                    where stroke.side == side && visible.contains(stroke.layer)
                    {
                        CanvasRenderer.render(stroke, in: context, size: size)
                    }
                }
                .frame(width: 40, height: 34)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(
                            index
                                == (model.previewIndex
                                    ?? model.currentFrameIndex)
                                ? MirrorShadeTheme.accent
                                : Color.white.opacity(0.2),
                            lineWidth: index == model.currentFrameIndex ? 2 : 1
                        )
                }
                if let frameTag = model.tag(for: frame) {
                    RoundedRectangle(cornerRadius: 2).fill(frameTag.color)
                        .frame(width: 40, height: 4)
                } else {
                    Color.clear.frame(width: 40, height: 4)
                }
                Text("\(index + 1)").font(
                    .system(size: 9, weight: .bold).monospacedDigit()
                )
            }
        }
        .contextMenu {
            Menu("Tag zuweisen") {
                ForEach(model.tags) { tag in
                    Button {
                        model.assignTag(tag.id, toFrameAt: index)
                    } label: {
                        Label(
                            tag.name,
                            systemImage: frame.tagID == tag.id
                                ? "checkmark" : "tag"
                        )
                    }
                }
                Divider()
                Button("Kein Tag", systemImage: "tag.slash") {
                    model.assignTag(nil, toFrameAt: index)
                }
            }
        }
    }
}
