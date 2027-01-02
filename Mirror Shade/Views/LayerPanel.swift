import SwiftUI

struct LayerPanel: View {

    @Bindable var model: EditorViewModel

    @State private var showClearAlert = false

    private var activeLayerName: String {
        if let index = LayerKind.custom.firstIndex(of: model.layer) {
            return String(
                localized: "Layer \(index + 1)",
                bundle: model.languageBundle,
                locale: Locale(identifier: model.appLanguage)
            )
        }
        return model.localizedName(model.layer.rawValue)
    }

    private var allLocked: Bool {
        model.editorLayers.allSatisfy {
            model.locked.contains($0)
        }
    }

    private var strokeCounts: [LayerKind: Int] {
        let side = model.side

        return model.strokes.reduce(into: [:]) { counts, stroke in
            guard stroke.appears(on: side, using: model.layerSides) else {
                return
            }
            counts[stroke.layer, default: 0] += 1
        }
    }

    var body: some View {
        let counts = strokeCounts

        NavigationStack {
            List {
                sidePicker
                layersSection(counts)
                actionSection
                clearSection(counts)
            }
            .navigationTitle("Layers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        model.showLayers = false
                    }
                }
            }
            .alert(
                "Clear layer?",
                isPresented: $showClearAlert
            ) {
                Button("Clear", role: .destructive) {
                    model.clearLayer()
                }

                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Clear all content from \(activeLayerName)?")
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Canvas Side

    private var sidePicker: some View {
        Section {
            Picker("Side", selection: $model.side) {
                ForEach(CanvasSide.allCases) { side in
                    Text(LocalizedStringKey(side.rawValue))
                        .tag(side)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            Button("Share body layers on both sides") {
                for kind in LayerKind.parts + [.base, .shade, .highlight] {
                    guard model.layerSides[kind] == nil else { continue }
                    switch kind {
                    case .leftEye, .rightEye, .mouth:
                        model.layerSides[kind] = .front
                    default:
                        model.layerSides[kind] = .both
                    }
                }
            }
        }
    }

    // MARK: - Layers

    private func layersSection(
        _ counts: [LayerKind: Int]
    ) -> some View {
        Section {
            ForEach(model.editorLayers) { layer in
                layerRow(
                    layer,
                    count: counts[layer, default: 0]
                )
            }
        } header: {
            HStack {
                Text("Layers")

                Spacer()

                Text("\(counts.values.reduce(0, +)) strokes")
                    .monospacedDigit()
            }
        }
    }

    private func layerRow(
        _ layer: LayerKind,
        count: Int
    ) -> some View {
        let selected = model.layer == layer
        let locked = model.locked.contains(layer)
        let visible = model.visibleLayers.contains(layer)

        return HStack(spacing: 4) {
            Button {
                withAnimation(.snappy(duration: 0.18)) {
                    model.layer = layer
                }
            } label: {
                HStack(spacing: 10) {
                    layerIcon(layer, selected: selected)

                    Text(layer.displayTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(
                            selected
                                ? MirrorShadeTheme.highlight
                                : MirrorShadeTheme.text
                        )
                        .lineLimit(1)

                    Text("\(count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)

                    if selected {
                        Image(systemName: "checkmark")
                            .font(.caption.bold())
                            .foregroundStyle(
                                MirrorShadeTheme.highlight
                            )
                    }

                    Spacer(minLength: 0)
                }
                .opacity(visible ? 1 : 0.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(
                selected ? .isSelected : []
            )

            Menu {
                Picker(
                    "Layer visibility",
                    selection: Binding(
                        get: { model.layerSides[layer] ?? .original },
                        set: { value in
                            model.layerSides[layer] =
                                value == .original ? nil : value
                        }
                    )
                ) {
                    Text("As drawn").tag(LayerSide.original)
                    Text("Both sides").tag(LayerSide.both)
                    Text("Front only").tag(LayerSide.front)
                    Text("Back only").tag(LayerSide.back)
                }
            } label: {
                Image(systemName: sideSymbol(for: layer))
                    .frame(width: 36, height: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Layer visibility")

            iconButton(
                locked ? "lock.fill" : "lock.open",
                title: locked ? "Unlock layer" : "Lock layer",
                color: locked ? .orange : .secondary
            ) {
                model.toggleLock(layer)
            }

            iconButton(
                visible ? "eye.fill" : "eye.slash",
                title: visible ? "Hide layer" : "Show layer",
                color: visible ? .primary : .secondary
            ) {
                model.toggleVisibility(layer)
            }
        }
        .listRowInsets(
            EdgeInsets(
                top: 3,
                leading: 12,
                bottom: 3,
                trailing: 6
            )
        )
        .listRowBackground(
            selected
                ? MirrorShadeTheme.accent.opacity(0.18)
                : MirrorShadeTheme.panel
        )
    }

    private func sideSymbol(for layer: LayerKind) -> String {
        switch model.layerSides[layer] ?? .original {
        case .original: "square.on.square"
        case .both: "square.on.square.fill"
        case .front: "1.square.fill"
        case .back: "2.square.fill"
        }
    }

    // MARK: - Layer Icon

    private func layerIcon(
        _ layer: LayerKind,
        selected: Bool
    ) -> some View {
        Image(systemName: symbol(for: layer))
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(
                selected
                    ? MirrorShadeTheme.highlight
                    : MirrorShadeTheme.text
            )
            .frame(width: 34, height: 34)
            .background(
                selected
                    ? MirrorShadeTheme.accent.opacity(0.25)
                    : MirrorShadeTheme.button,
                in: RoundedRectangle(cornerRadius: 9)
            )
            .accessibilityHidden(true)
    }

    private func symbol(for layer: LayerKind) -> String {
        switch layer {
        case .image:
            "photo"
        case .sketch:
            "pencil"
        case .base:
            "paintpalette.fill"
        case .shade:
            "moon.fill"
        case .highlight:
            "sun.max.fill"
        default:
            "square.stack.3d.up"
        }
    }

    // MARK: - Actions

    private var actionSection: some View {
        Section {
            HStack(spacing: 10) {
                Button {
                    model.copySketchFromOtherSide()
                } label: {
                    Label(
                        "Copy sketch",
                        systemImage: "doc.on.doc"
                    )
                    .frame(maxWidth: .infinity)
                }
                .disabled(model.locked.contains(.sketch))
                .accessibilityHint(
                    "Copy the sketch from the opposite side."
                )

                Button {
                    model.flipCurrentSide()
                } label: {
                    Label(
                        "Flip side",
                        systemImage: "arrow.left.and.right"
                    )
                    .frame(maxWidth: .infinity)
                }
                .disabled(allLocked)
                .accessibilityHint(
                    "Flip the current side horizontally."
                )
            }
            .font(.subheadline.weight(.medium))
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }

    // MARK: - Clear Layer

    private func clearSection(
        _ counts: [LayerKind: Int]
    ) -> some View {
        Section {
            Button(role: .destructive) {
                showClearAlert = true
            } label: {
                Label(
                    "Clear \(activeLayerName)",
                    systemImage: "trash"
                )
                .frame(maxWidth: .infinity)
            }
            .disabled(
                model.locked.contains(model.layer)
                    || counts[model.layer, default: 0] == 0
            )
        }
    }

    // MARK: - Components

    private func iconButton(
        _ icon: String,
        title: LocalizedStringKey,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(title))
        .help(Text(title))
    }
}
