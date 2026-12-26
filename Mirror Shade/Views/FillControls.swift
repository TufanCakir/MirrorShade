import SwiftUI

struct FillControls: View {

    let model: EditorViewModel

    private var mode: FillMode {
        model.fill.mode
    }

    private var modeTitle: LocalizedStringKey {
        mode == .reshape
            ? (model.fill.warpTool ?? .push).title
            : LocalizedStringKey(mode.rawValue)
    }

    private var hasPreview: Bool {
        mode == .replace && !model.fillPreview.isEmpty
    }

    var body: some View {
        HStack(spacing: 6) {
            modeButton

            Spacer(minLength: 0)

            controls
        }
        .font(.subheadline)
        .buttonStyle(.plain)
        .frame(minHeight: 38)
        .animation(.snappy(duration: 0.18), value: mode)
        .animation(.snappy(duration: 0.18), value: model.fillBusy)
        .animation(.snappy(duration: 0.18), value: hasPreview)
    }

    // MARK: - Mode

    private var modeButton: some View {
        Button {
            model.showFill = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: mode.symbol)
                    .contentTransition(.symbolEffect(.replace))

                Text(modeTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(MirrorShadeTheme.highlight)
            .padding(.horizontal, 10)
            .frame(minHeight: 34)
            .background(
                MirrorShadeTheme.accent.opacity(0.20),
                in: RoundedRectangle(cornerRadius: 10)
            )
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(modeTitle))
        .accessibilityHint(
            "Choose a fill mode and adjust settings."
        )
        .help("Fill settings")
    }

    // MARK: - Controls

    @ViewBuilder
    private var controls: some View {
        if model.fillBusy {
            ProgressView()
                .controlSize(.small)

            cancelButton

        } else if mode == .polygon {
            polygonControls

        } else if hasPreview {
            previewControls

        } else {
            fillInfo
        }
    }

    // MARK: - Polygon

    @ViewBuilder
    private var polygonControls: some View {
        Label(
            "\(model.draft.count)",
            systemImage: "point.3.connected.trianglepath.dotted"
        )
        .font(.caption.monospacedDigit())
        .foregroundStyle(MirrorShadeTheme.muted)
        .accessibilityLabel(
            "\(model.draft.count) points"
        )

        iconButton("Remove point", "delete.left") {
            model.removeVertex()
        }
        .disabled(model.draft.isEmpty)

        iconButton("Apply", "checkmark", highlighted: true) {
            model.computeFill(preview: false)
        }
        .disabled(model.draft.count < 3)

        cancelButton
    }

    // MARK: - Replacement Preview

    @ViewBuilder
    private var previewControls: some View {
        frameMenu

        iconButton("Apply", "checkmark", highlighted: true) {
            model.commitFill(model.fillPreview)
        }

        cancelButton
    }

    private var frameMenu: some View {
        Menu {
            ForEach(
                model.fillPreview.keys.sorted(),
                id: \.self
            ) { index in
                if model.frames.indices.contains(index) {
                    Button {
                        model.previewIndex = index
                    } label: {
                        Label(
                            model.frames[index].name,
                            systemImage: model.previewIndex == index
                                ? "checkmark"
                                : "film"
                        )
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "film")

                Text("\(model.fillPreview.count)")
                    .monospacedDigit()

                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(MirrorShadeTheme.text)
            .padding(.horizontal, 8)
            .frame(minHeight: 34)
            .background(
                MirrorShadeTheme.button,
                in: RoundedRectangle(cornerRadius: 10)
            )
        }
        .accessibilityLabel("Preview frames")
        .help("Preview frames")
    }

    // MARK: - Information

    @ViewBuilder
    private var fillInfo: some View {
        if mode == .replace {
            Text("Tap to preview")
                .font(.caption)
                .foregroundStyle(MirrorShadeTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        } else {
            Label(
                LocalizedStringKey(model.layer.rawValue),
                systemImage: "square.stack.3d.up"
            )
            .font(.caption.weight(.medium))
            .foregroundStyle(MirrorShadeTheme.muted)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }

        if mode != .reshape {
            Text(
                model.fill.opacity,
                format: .percent.precision(.fractionLength(0))
            )
            .font(.caption.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(MirrorShadeTheme.text)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(
                MirrorShadeTheme.button,
                in: RoundedRectangle(cornerRadius: 8)
            )
            .accessibilityLabel("Fill opacity")
        }
    }

    // MARK: - Components

    private var cancelButton: some View {
        iconButton("Cancel", "xmark") {
            model.cancelFill()
        }
    }

    private func iconButton(
        _ title: LocalizedStringKey,
        _ icon: String,
        highlighted: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(
                    highlighted
                        ? MirrorShadeTheme.background
                        : MirrorShadeTheme.text
                )
                .frame(width: 36, height: 34)
                .background(
                    highlighted
                        ? MirrorShadeTheme.highlight
                        : MirrorShadeTheme.button,
                    in: RoundedRectangle(cornerRadius: 10)
                )
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(title))
        .help(Text(title))
    }
}
