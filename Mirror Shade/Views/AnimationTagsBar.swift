import SwiftUI

struct AnimationTagsBar: View {
    let model: EditorViewModel

    var body: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    chip(nil, count: model.frames.count)
                    ForEach(model.tags) { tag in
                        chip(tag, count: model.frameCount(for: tag))
                    }
                }
            }
            .frame(maxWidth: .infinity)

            Button {
                model.showTagManager = true
            } label: {
                Label("Tags", systemImage: "tag.fill")
                    .labelStyle(.iconOnly)
                    .font(.footnote.bold())
                    .foregroundStyle(MirrorShadeTheme.highlight)
                    .frame(width: 36, height: 28)
                    .background(MirrorShadeTheme.button, in: Capsule())
                    .frame(width: 44, height: 32)
                    .contentShape(Rectangle())
            }
            .help("Tags")
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func chip(_ tag: AnimationTag?, count: Int) -> some View {
        let selected = model.selectedTagID == tag?.id
        let color = tag?.color ?? .white

        return Button {
            if let tag { model.selectTag(tag) } else { model.selectAllFrames() }
        } label: {
            HStack(spacing: 4) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(verbatim: tag?.name ?? model.localizedName("All frames"))
                    .fontWeight(.semibold)
                Text(count, format: .number)
                    .monospacedDigit().opacity(0.8)
            }
            .font(.caption2)
            .lineLimit(1)
            .foregroundStyle(MirrorShadeTheme.text)
            .padding(.horizontal, 8)
            .frame(minHeight: 28)
            .background(
                selected ? MirrorShadeTheme.accent : MirrorShadeTheme.button,
                in: Capsule()
            )
            .overlay {
                if selected { Capsule().strokeBorder(color, lineWidth: 1) }
            }
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
