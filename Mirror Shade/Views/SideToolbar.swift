import SwiftUI

struct SideToolbar: View {

    @Bindable var model: EditorViewModel
    @State private var play = false

    @Environment(\.horizontalSizeClass)
    private var sizeClass

    private var compact: Bool {
        sizeClass == .compact
    }

    private var isLocked: Bool {
        model.locked.contains(model.layer)
    }

    var body: some View {
        HStack(spacing: 5) {
            sidePicker

            Menu {
                Button("Off") { model.mirrorMode = false }
                symmetryButton("Vertical axis", .vertical)
                symmetryButton("Horizontal axis", .horizontal)
                if model.brush != .fill {
                    symmetryButton("Both axes", .both)
                    Section("Radial symmetry") {
                        ForEach([3, 4, 5, 6, 8, 12, 16], id: \.self) { count in
                            symmetryButton("\(count) rays", .radial(count))
                        }
                    }
                }
            } label: {
                Image(systemName: symmetryIcon)
                    .frame(width: 36, height: 34)
                    .foregroundStyle(
                        model.mirrorMode
                            ? MirrorShadeTheme.background
                            : MirrorShadeTheme.text
                    )
                    .background(
                        model.mirrorMode
                            ? MirrorShadeTheme.highlight
                            : MirrorShadeTheme.button,
                        in: RoundedRectangle(cornerRadius: 10)
                    )
            }
            .accessibilityLabel("Mirror")

            toggleButton(
                "Ghost",
                icon: model.onionSkin ? "eye.fill" : "eye.slash",
                isOn: $model.onionSkin
            )

            Button("Playground", systemImage: "play.rectangle.fill") {
                model.isPlaying = false
                play = true
            }
            .labelStyle(.iconOnly)
            .frame(width: 36, height: 36)
            .foregroundStyle(MirrorShadeTheme.highlight)
            .fullScreenCover(isPresented: $play) {
                SpritePlayground(model: model)
            }

            Spacer(minLength: 0)

            layerMenu
        }
        .padding(4)
        .background(
            MirrorShadeTheme.panel,
            in: RoundedRectangle(cornerRadius: 14)
        )
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.18), value: model.side)
    }

    private var symmetryIcon: String {
        switch model.symmetry {
        case .vertical: "rectangle.split.2x1"
        case .horizontal: "rectangle.split.1x2"
        case .both: "square.grid.2x2"
        case .radial: "sun.max"
        }
    }

    private func symmetryButton(
        _ title: LocalizedStringKey,
        _ mode: DrawingSymmetry
    ) -> some View {
        Button {
            model.symmetry = mode
            model.mirrorMode = true
        } label: {
            if model.mirrorMode && model.symmetry == mode {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    // MARK: - Canvas Side

    private var sidePicker: some View {
        Picker("Side", selection: $model.side) {
            ForEach(CanvasSide.allCases) { side in
                Text(LocalizedStringKey(side.rawValue))
                    .tag(side)
            }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: compact ? 180 : 240)
        .layoutPriority(1)
    }

    // MARK: - Layer Menu

    private var layerMenu: some View {
        Menu {
            Button("Layer timeline", systemImage: "square.stack.3d.up") {
                model.showLayerStrip.toggle()
            }
            Picker("Layer", selection: $model.layer) {
                ForEach(model.editorLayers) { layer in
                    Label(
                        layer.displayTitle,
                        systemImage: layerIcon(layer)
                    )
                    .tag(layer)
                }
            }

            Divider()

            Button(
                "Manage layers…",
                systemImage: "square.3.layers.3d"
            ) {
                model.showLayers = true
            }

        } label: {
            HStack(spacing: 5) {
                Image(systemName: layerIcon(model.layer))

                if !compact {
                    Text(model.layer.displayTitle)
                        .lineLimit(1)
                }

                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(
                isLocked
                    ? Color.orange
                    : MirrorShadeTheme.highlight
            )
            .padding(.horizontal, 9)
            .frame(minHeight: 34)
            .background(
                MirrorShadeTheme.accent.opacity(0.20),
                in: RoundedRectangle(cornerRadius: 10)
            )
            .contentShape(Rectangle())
        } primaryAction: {
            model.isPlaying = false
            model.showLayerStrip.toggle()
        }
        .accessibilityLabel("Layers")
        .accessibilityValue(
            Text(model.layer.displayTitle)
        )
        .help("Manage layers")
    }

    private func layerIcon(_ layer: LayerKind) -> String {
        if model.locked.contains(layer) {
            return "lock.fill"
        }

        if !model.visibleLayers.contains(layer) {
            return "eye.slash"
        }

        return "square.stack.3d.up"
    }

    // MARK: - Toggle Button

    private func toggleButton(
        _ title: LocalizedStringKey,
        icon: String,
        isOn: Binding<Bool>
    ) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.18)) {
                isOn.wrappedValue.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .contentTransition(.symbolEffect(.replace))

                if !compact {
                    Text(title)
                        .lineLimit(1)
                }
            }
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 9)
            .frame(minWidth: 36, minHeight: 34)
            .foregroundStyle(
                isOn.wrappedValue
                    ? MirrorShadeTheme.background
                    : MirrorShadeTheme.text
            )
            .background(
                isOn.wrappedValue
                    ? MirrorShadeTheme.highlight
                    : MirrorShadeTheme.button,
                in: RoundedRectangle(cornerRadius: 10)
            )
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(
            isOn.wrappedValue ? .isSelected : []
        )
        .help(Text(title))
    }
}
