import SwiftUI

struct EditorDock<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 4, content: content)
            .padding(6)
            .studioPanel()
            .buttonStyle(.plain)
    }
}

struct EditorToolRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: MirrorShadeTheme.toolSpacing, content: content)
        }
    }
}

struct EditorToolLabel: View {
    let icon: String
    let title: LocalizedStringKey
    var selected = false
    var showTitle = false

    var body: some View {
        HStack(spacing: MirrorShadeTheme.toolSpacing) {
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
        .studioTool(selected: selected)
        .accessibilityLabel(title)
        .help(title)
    }
}
