import SwiftUI

enum StudioTool: CaseIterable {
    case depth, bevel, strength, smoothness, roughness

    var title: LocalizedStringKey {
        switch self {
        case .depth: "Depth"
        case .bevel: "Bevel"
        case .strength: "Inflate Strength"
        case .smoothness: "Smoothness"
        case .roughness: "Roughness"
        }
    }

    var symbol: String {
        switch self {
        case .depth: "square.3.layers.3d"
        case .bevel: "rectangle.roundedtop"
        case .strength: "arrow.up.left.and.arrow.down.right"
        case .smoothness: "water.waves"
        case .roughness: "sun.max"
        }
    }

    var keyPath: WritableKeyPath<StudioSession, Float> {
        switch self {
        case .depth: \.depth
        case .bevel: \.settings.bevel
        case .strength: \.settings.strength
        case .smoothness: \.settings.smoothness
        case .roughness: \.settings.roughness
        }
    }
}

struct StudioDock: View {
    @Binding var session: StudioSession
    @Binding var selection: StudioTool?

    let openSculpt: () -> Void
    let openTimeline: () -> Void

    var body: some View {
        EditorDock {
            if let selection {
                adjustment(selection)
                Divider().overlay(MirrorShadeTheme.divider)
            }
            HStack(spacing: 4) {
                Button(action: openSculpt) {
                    EditorToolLabel(icon: "paintbrush", title: "Sculpt")
                }
                Button(action: openTimeline) {
                    EditorToolLabel(
                        icon: "figure.stand",
                        title: "Rig and animate"
                    )
                }
                ForEach(StudioTool.allCases, id: \.self) { tool in
                    if tool != .strength || session.settings.inflate {
                        toolButton(tool)
                    }
                }
            }
        }
    }

    private func toolButton(_ tool: StudioTool) -> some View {
        let active = selection == tool
        let value = session[keyPath: tool.keyPath]
        let label =
            tool == .depth
            ? Text("\(Int(value)) mm")
            : Text(value, format: .percent.precision(.fractionLength(0)))
        return Button {
            selection = active ? nil : tool
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tool.symbol).font(.body.weight(.medium))
                label.font(.caption2.monospacedDigit()).lineLimit(1)
            }
            .foregroundStyle(
                active ? MirrorShadeTheme.highlight : MirrorShadeTheme.text
            )
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                active
                    ? MirrorShadeTheme.accent.opacity(0.25)
                    : MirrorShadeTheme.button,
                in: .rect(cornerRadius: 10)
            )
            .contentShape(Rectangle())
        }
        .accessibilityLabel(tool.title)
        .accessibilityValue(label)
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(tool.title)
    }

    private func adjustment(_ tool: StudioTool) -> some View {
        let value = $session[dynamicMember: tool.keyPath]
        return HStack(spacing: 6) {
            Text(tool.title)
                .font(.caption.bold())
                .frame(maxWidth: 105, alignment: .leading)
            Slider(
                value: value,
                in: tool == .depth ? 1...60 : 0...1,
                step: tool == .depth ? 1 : 0.05
            ) {
                Text(tool.title)
            }
            Button {
                selection = nil
            } label: {
                Image(systemName: "chevron.down")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Collapse controls")
        }
        .padding(.leading, 6)
    }
}
