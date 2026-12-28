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
        let used = Set(strokes.filter { $0.side == side }.map(\.layer))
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
            strokes.contains(where: { $0.side == side && $0.layer == layer })
        else { return nil }
        let used = Set(strokes.filter { $0.side == side }.map(\.layer))
        let target =
            stack[..<index].last(where: { used.contains($0) })
            ?? stack[index - 1]
        guard !locked.contains(target), visibleLayers.contains(target) else {
            return nil
        }
        return target
    }

    func mergeDown() {
        guard let target = mergeTarget else { return }
        cancelFill()
        pushHistory()
        let upper = strokes.filter { $0.side == side && $0.layer == layer }
        var result = strokes.filter { $0.side != side || $0.layer != layer }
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
        VStack(spacing: 4) {
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 6) {
                        ForEach(model.editorLayers) { kind in
                            Button {
                                model.layer = kind
                            } label: {
                                VStack(spacing: 2) {
                                    LayerThumbnail(model: model, kind: kind)
                                    Text(kind.displayTitle).font(.caption2)
                                        .lineLimit(1)
                                }
                                .padding(5)
                                .background(
                                    kind == active
                                        ? MirrorShadeTheme.accent
                                        : MirrorShadeTheme.button,
                                    in: RoundedRectangle(cornerRadius: 9)
                                )
                                .opacity(
                                    model.visibleLayers.contains(kind) ? 1 : 0.5
                                )
                            }
                            .id(kind)
                            .accessibilityAddTraits(
                                kind == active ? .isSelected : []
                            )
                        }
                    }
                }
                .onChange(of: active, initial: true) { reader.scrollTo(active) }
            }
            HStack {
                Button("Add layer", systemImage: "plus") { model.createLayer() }
                    .disabled(model.nextLayer == nil)
                Spacer()
                Button(
                    "Visibility",
                    systemImage: visible ? "eye.fill" : "eye.slash"
                ) { model.toggleVisibility(active) }
                Spacer()
                Button(
                    "Lock layer",
                    systemImage: locked ? "lock.fill" : "lock.open"
                ) { model.toggleLock(active) }
                Spacer()
                Button("Merge down", systemImage: "square.stack.3d.down.right")
                { model.mergeDown() }
                .disabled(model.mergeTarget == nil)
                Spacer()
                Button("Delete layer", systemImage: "trash", role: .destructive)
                { removing = true }
                .disabled(locked)
                Spacer()
                Button("Manage layers…", systemImage: "ellipsis.circle") {
                    model.showLayers = true
                }
                Spacer()
                Button("Done", systemImage: "xmark.circle") {
                    model.showLayerStrip = false
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .controlSize(.small)
            .confirmationDialog("Clear layer?", isPresented: $removing) {
                Button("Clear", role: .destructive) {
                    model.clearLayer()
                    if !model.editorLayers.contains(active) {
                        model.layer = .sketch
                    }
                }
            }
        }
        .disabled(model.isPlaying || model.isDrawing)
        .padding(6)
        .background(
            MirrorShadeTheme.panel,
            in: RoundedRectangle(cornerRadius: 14)
        )
    }
}

private struct LayerThumbnail: View {
    let model: EditorViewModel
    let kind: LayerKind
    var body: some View {
        let strokes = model.strokes.filter {
            $0.side == model.side && $0.layer == kind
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
        .frame(width: 50, height: 35)
        .background(.gray.opacity(0.35))
        .clipped()
    }
}
