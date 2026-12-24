import SwiftUI

struct LayerPanel: View {
    let model: EditorViewModel

    var body: some View {
        NavigationStack {
            List {
                Section(
                    "\(model.localizedName(model.side.rawValue)) – aktive Ebene: \(model.localizedName(model.layer.rawValue))"
                ) {
                    ForEach(LayerKind.allCases) { kind in
                        HStack {
                            Button {
                                model.layer = kind
                            } label: {
                                HStack {
                                    Image(
                                        systemName: model.layer == kind
                                            ? "largecircle.fill.circle"
                                            : "circle"
                                    )
                                    Text(LocalizedStringKey(kind.rawValue))
                                    Text(
                                        "(\(model.strokes.filter { $0.side == model.side && $0.layer == kind }.count))"
                                    )
                                    .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button {
                                model.toggleLock(kind)
                            } label: {
                                Image(
                                    systemName: model.locked.contains(kind)
                                        ? "lock.fill" : "lock.open"
                                )
                                .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(
                                model.locked.contains(kind)
                                    ? "Unlock layer" : "Lock layer"
                            )
                            Button {
                                model.toggleVisibility(kind)
                            } label: {
                                Image(
                                    systemName: model.visibleLayers.contains(
                                        kind
                                    )
                                        ? "eye" : "eye.slash"
                                )
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(
                                model.visibleLayers.contains(kind)
                                    ? "Hide layer" : "Show layer"
                            )
                        }
                    }
                }
                Section("Vorder-/Rückseite") {
                    Button(
                        "Skizze der \(model.localizedName(model.side.other.rawValue)) hierher kopieren (Vorlage)",
                        systemImage: "doc.on.doc"
                    ) { model.copySketchFromOtherSide() }.disabled(
                        model.locked.contains(.sketch)
                    )
                    Button(
                        "\(model.localizedName(model.side.rawValue)) horizontal spiegeln",
                        systemImage: "arrow.left.and.right"
                    ) { model.flipCurrentSide() }.disabled(
                        model.locked.count == LayerKind.allCases.count
                    )
                }
                Section {
                    Button(
                        "Aktive Ebene leeren",
                        systemImage: "trash",
                        role: .destructive
                    ) {
                        model.clearLayer()
                    }.disabled(model.locked.contains(model.layer))
                }
            }
            .navigationTitle("Ebenen")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { model.showLayers = false }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
