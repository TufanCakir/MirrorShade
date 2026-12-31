import SwiftUI

struct EditorDock<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 4, content: content)
            .padding(6)
            .background(
                MirrorShadeTheme.panel,
                in: RoundedRectangle(cornerRadius: 16)
            )
            .buttonStyle(.plain)
    }
}

struct EditorToolRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4, content: content)
        }
    }
}

struct EditorToolLabel: View {
    let icon: String
    let title: LocalizedStringKey
    var selected = false
    var showTitle = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))

            if selected && showTitle {
                Text(title)
                    .font(.caption.bold())
                    .fixedSize()
            }
        }
        .padding(.horizontal, 9)
        .frame(minWidth: 40, minHeight: 38)
        .foregroundStyle(
            selected
                ? MirrorShadeTheme.background
                : MirrorShadeTheme.text
        )
        .background(
            selected
                ? MirrorShadeTheme.highlight
                : MirrorShadeTheme.button,
            in: RoundedRectangle(cornerRadius: 11)
        )
        .contentShape(Rectangle())
        .accessibilityLabel(title)
        .help(title)
    }
}
