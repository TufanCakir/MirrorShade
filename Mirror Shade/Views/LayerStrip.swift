import SwiftUI

extension LayerKind {
    var displayTitle: LocalizedStringKey {
        switch self {
        case .torso: "Torso"
        case .leftThigh: "Left thigh"
        case .leftShin: "Left shin"
        case .rightThigh: "Right thigh"
        case .rightShin: "Right shin"
        case .leftArm: "Left upper arm"
        case .leftForearm: "Left forearm"
        case .leftHand: "Left hand"
        case .rightArm: "Right upper arm"
        case .rightForearm: "Right forearm"
        case .rightHand: "Right hand"
        case .head: "Head"
        case .leftEye: "Left eye"
        case .rightEye: "Right eye"
        case .mouth: "Mouth"
        default:
            if let index = Self.custom.firstIndex(of: self) {
                "Layer \(index + 1)"
            } else {
                LocalizedStringKey(rawValue)
            }
        }
    }
}

extension EditorViewModel {
    var editorLayers: [LayerKind] {
        let used = Set(
            strokes.filter { $0.appears(on: side, using: layerSides) }.map(
                \.layer
            )
        )
        return LayerKind.allCases.filter {
            LayerKind.standard.contains($0) || used.contains($0)
        }
    }

    func validateActiveLayer() {
        if !LayerKind.standard.contains(layer) && !editorLayers.contains(layer)
        {
            layer = .sketch
        }
    }

    var nextLayer: LayerKind? {
        let used = Set(editorLayers)
        return LayerKind.custom.first {
            !used.contains($0) && !locked.contains($0)
        }
    }

    func createLayer() {
        guard let nextLayer else { return }
        cancelFill()
        pushHistory()
        layer = nextLayer
        visibleLayers.insert(layer)
        // An invisible marker lets an empty layer participate in frame snapshots and undo.
        strokes.append(
            Stroke(
                side: side,
                layer: layer,
                brush: .ink,
                color: RGBA(r: 0, g: 0, b: 0, a: 0),
                width: 0,
                opacity: 0,
                hardness: 1,
                points: []
            )
        )
    }

    var mergeTarget: LayerKind? {
        let stack = editorLayers
        guard let index = stack.firstIndex(of: layer), index > 0,
            !locked.contains(layer), visibleLayers.contains(layer),
            strokes.contains(where: {
                $0.appears(on: side, using: layerSides) && $0.layer == layer
            })
        else { return nil }
        let used = Set(
            strokes.filter { $0.appears(on: side, using: layerSides) }.map(
                \.layer
            )
        )
        let target =
            stack[..<index].last(where: { used.contains($0) })
            ?? stack[index - 1]
        guard layerSides[target] == layerSides[layer], !locked.contains(target),
            visibleLayers.contains(target)
        else {
            return nil
        }
        return target
    }

    func mergeDown() {
        guard let target = mergeTarget else { return }
        cancelFill()
        pushHistory()
        let upper = strokes.filter {
            $0.appears(on: side, using: layerSides) && $0.layer == layer
        }
        var result = strokes.filter {
            !$0.appears(on: side, using: layerSides) || $0.layer != layer
        }
        for var stroke in upper {
            stroke.layer = target
            result.append(stroke)
        }
        strokes = result
        layer = target
    }
}

struct LayerStrip: View {
    let model: EditorViewModel
    @State private var removing = false

    var body: some View {
        let active = model.layer
        let locked = model.locked.contains(active)
        let visible = model.visibleLayers.contains(active)
        let used = Set(
            model.strokes.filter {
                $0.appears(on: model.side, using: model.layerSides)
            }.map(\.layer)
        )
        let layers = model.editorLayers.filter {
            $0 == active || used.contains($0)
        }
        HStack(spacing: MirrorShadeTheme.toolSpacing) {
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: MirrorShadeTheme.toolSpacing) {
                        ForEach(layers) { kind in
                            Button {
                                model.layer = kind
                            } label: {
                                LayerThumbnail(model: model, kind: kind)
                                    .opacity(
                                        model.visibleLayers.contains(kind)
                                            ? 1 : 0.4
                                    )
                                    .overlay(alignment: .bottomTrailing) {
                                        if model.locked.contains(kind)
                                            || !model.visibleLayers.contains(
                                                kind
                                            )
                                        {
                                            Image(
                                                systemName: model.locked
                                                    .contains(kind)
                                                    ? "lock.fill" : "eye.slash"
                                            )
                                            .font(.caption2).padding(3)
                                            .background(
                                                .black.opacity(0.7),
                                                in: Circle()
                                            )
                                        }
                                    }
                                    .clipShape(
                                        RoundedRectangle(cornerRadius: 6)
                                    )
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 6)
                                            .strokeBorder(
                                                kind == active
                                                    ? MirrorShadeTheme.highlight
                                                    : .clear,
                                                lineWidth: 2
                                            )
                                    }
                            }
                            .id(kind)
                            .accessibilityLabel(Text(kind.displayTitle))
                            .accessibilityAddTraits(
                                kind == active ? .isSelected : []
                            )
                            .contextMenu { actions(kind) }
                        }
                    }
                }
                .frame(height: 36)
                .onChange(of: active, initial: true) { reader.scrollTo(active) }
            }
            Button("Add layer", systemImage: "plus") { model.createLayer() }
                .labelStyle(.iconOnly)
                .disabled(model.nextLayer == nil)
                .frame(width: 36, height: 36)
            Button(
                "Visibility",
                systemImage: visible ? "eye.fill" : "eye.slash"
            ) {
                model.toggleVisibility(active)
            }
            .labelStyle(.iconOnly)
            .frame(width: 36, height: 36)
            Menu {
                actions(active)
                Button("Manage layers…", systemImage: "square.stack.3d.up") {
                    model.showLayers = true
                }
            } label: {
                Image(systemName: locked ? "lock.fill" : "ellipsis.circle")
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Manage layers…")
        }
        .buttonStyle(.plain)
        .confirmationDialog("Clear layer?", isPresented: $removing) {
            Button("Clear", role: .destructive) { model.clearLayer() }
        }
        .disabled(model.isPlaying || model.isDrawing)
        .frame(height: 36)
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .studioPanel()
    }

    @ViewBuilder private func actions(_ kind: LayerKind) -> some View {
        let locked = model.locked.contains(kind)
        if model.canCopyToOtherSide(kind, in: model.strokes) {
            Button("Copy layer to other side", systemImage: "square.on.square")
            {
                model.copyLayerToOtherSide(kind)
            }
            .disabled(
                locked || model.isPlaying || model.isDrawing || model.fillBusy
            )
        }
        Button(
            locked ? "Unlock layer" : "Lock layer",
            systemImage: locked ? "lock.open" : "lock.fill"
        ) {
            model.toggleLock(kind)
        }
        if kind == model.layer {
            Button("Merge down", systemImage: "square.stack.3d.down.right") {
                model.mergeDown()
            }
            .disabled(model.mergeTarget == nil)
        }
        Button("Delete layer", systemImage: "trash", role: .destructive) {
            model.layer = kind
            removing = true
        }
        .disabled(locked)
    }
}

private struct LayerThumbnail: View {
    let model: EditorViewModel
    let kind: LayerKind
    var body: some View {
        let strokes = model.strokes.filter {
            $0.appears(on: model.side, using: model.layerSides)
                && $0.layer == kind
        }
        Canvas { context, size in
            for stroke in strokes where stroke.opacity > 0 {
                CanvasRenderer.render(stroke, in: context, size: size)
            }
        }
        .aspectRatio(
            CGFloat(model.canvasWidth) / CGFloat(model.canvasHeight),
            contentMode: .fit
        )
        .frame(width: 40, height: 34)
        .background(.gray.opacity(0.35))
        .clipped()
    }
}
