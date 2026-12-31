import SwiftUI

enum MirrorShadeTheme {
    static let background = Color(hex: "#0D0D14")
    static let panel = Color(hex: "#1A1A24")
    static let button = Color(hex: "#2A2A38")
    static let accent = Color(hex: "#8B5CF6")
    static let highlight = Color(hex: "#B69AFF")
    static let text = Color(hex: "#F5F5FA")
    static let muted = Color(hex: "#A6A6B8")
    static let divider = Color(hex: "#343445")
    static let toolSpacing: CGFloat = 4
    static let toolRadius: CGFloat = 10
    static let panelRadius: CGFloat = 14
}

extension View {
    func studioTool(selected: Bool) -> some View {
        foregroundStyle(
            selected ? MirrorShadeTheme.background : MirrorShadeTheme.text
        )
        .background(
            selected ? MirrorShadeTheme.highlight : MirrorShadeTheme.button,
            in: .rect(cornerRadius: MirrorShadeTheme.toolRadius)
        )
        .contentShape(Rectangle())
    }

    func studioPanel() -> some View {
        let shape = RoundedRectangle(cornerRadius: MirrorShadeTheme.panelRadius)
        return background(MirrorShadeTheme.panel, in: shape)
            .overlay {
                shape.strokeBorder(MirrorShadeTheme.divider, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}
