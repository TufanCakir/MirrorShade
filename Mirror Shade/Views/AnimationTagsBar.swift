import SwiftUI

struct AnimationTagsBar: View {
    let model: EditorViewModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                tagChip(
                    name: model.localizedName("All frames"),
                    color: .white,
                    count: model.syncedFrames.count,
                    selected: model.selectedTagID == nil
                ) {
                    model.selectAllFrames()
                }
                ForEach(model.tags) { tag in
                    tagChip(
                        name: tag.name,
                        color: tag.color,
                        count: model.frameCount(for: tag),
                        selected: model.selectedTagID == tag.id
                    ) {
                        model.selectTag(tag)
                    }
                }
                Button {
                    model.showTagManager = true
                } label: {
                    Label("Tags", systemImage: "tag.fill")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 9).frame(minHeight: 34)
                        .background(MirrorShadeTheme.button, in: Capsule())
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func tagChip(
        name: String,
        color: Color,
        count: Int,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(name).font(.system(size: 11, weight: .bold))
                Text("\(count)").font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(.horizontal, 9).frame(minHeight: 34)
            .background(
                selected ? MirrorShadeTheme.accent : MirrorShadeTheme.button,
                in: Capsule()
            )
            .overlay(
                Capsule().stroke(
                    selected ? Color.clear : color.opacity(0.55),
                    lineWidth: 1
                )
            )
        }
    }
}
