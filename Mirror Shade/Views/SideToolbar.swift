import SwiftUI

struct SideToolbar: View {
    let model: EditorViewModel
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(CanvasSide.allCases) { item in
                    Button {
                        model.side = item
                    } label: {
                        Text(LocalizedStringKey(item.rawValue))
                            .font(.subheadline.bold()).fixedSize()
                            .padding(.horizontal, 8).frame(minHeight: 44)
                            .background(
                                model.side == item
                                    ? MirrorShadeTheme.highlight
                                    : MirrorShadeTheme.button,
                                in: Capsule()
                            )
                            .foregroundStyle(
                                model.side == item
                                    ? MirrorShadeTheme.background
                                    : MirrorShadeTheme.text
                            )
                    }
                    .accessibilityHint("Seite")
                    .accessibilityAddTraits(
                        model.side == item ? .isSelected : []
                    )
                }
                toggleChip(
                    icon: "rectangle.split.2x1",
                    label: "Spiegel",
                    isOn: model.mirrorMode
                ) {
                    model.mirrorMode.toggle()
                }
                toggleChip(icon: "eye", label: "Ghost", isOn: model.onionSkin) {
                    model.onionSkin.toggle()
                }
                Spacer()
                Menu {
                    ForEach(LayerKind.allCases) { kind in
                        Button {
                            model.layer = kind
                        } label: {
                            Label(
                                LocalizedStringKey(kind.rawValue),
                                systemImage: model.layer == kind
                                    ? "checkmark" : "square.stack.3d.up"
                            )
                        }
                    }
                    Divider()
                    Button(
                        "Ebenen verwalten …",
                        systemImage: "square.3.layers.3d"
                    ) { model.showLayers = true }
                } label: {
                    HStack(spacing: 5) {
                        Image(
                            systemName: model.locked.contains(model.layer)
                                ? "lock.fill" : "square.stack.3d.up"
                        )
                        if sizeClass != .compact {
                            Text(LocalizedStringKey(model.layer.rawValue))
                        }
                    }
                    .font(.subheadline.bold())
                    .padding(.horizontal, 6).frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(
                        Text(LocalizedStringKey(model.layer.rawValue))
                    )
                    .background(
                        MirrorShadeTheme.accent.opacity(0.35),
                        in: Capsule()
                    )
                }
            }
        }
        .animation(.easeInOut(duration: 0.18), value: model.side)
    }

    private func toggleChip(
        icon: String,
        label: String,
        isOn: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                if sizeClass != .compact { Text(LocalizedStringKey(label)) }
            }
            .font(.subheadline.bold())
            .padding(.horizontal, 6).frame(minWidth: 44, minHeight: 44)
            .accessibilityLabel(Text(LocalizedStringKey(label)))
            .accessibilityAddTraits(isOn ? .isSelected : [])
            .background(
                isOn ? MirrorShadeTheme.accent : MirrorShadeTheme.button,
                in: Capsule()
            )
        }
    }
}
