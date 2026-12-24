import SwiftUI

struct FillControls: View {
    let model: EditorViewModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                Button {
                    model.showFill = true
                } label: {
                    Label(
                        LocalizedStringKey(model.fill.mode.rawValue),
                        systemImage: "slider.horizontal.3"
                    )
                }
                .accessibilityHint("Choose a fill mode and adjust settings.")
                if model.fillBusy {
                    ProgressView()
                    Button("Cancel", systemImage: "xmark") {
                        model.cancelFill()
                    }
                    .labelStyle(.iconOnly)
                } else if model.fill.mode == .polygon {
                    Button("Remove point", systemImage: "delete.left") {
                        model.removeVertex()
                    }.labelStyle(.iconOnly).disabled(model.draft.isEmpty)
                    Button("Apply") { model.computeFill(preview: false) }
                        .disabled(
                            model.draft.count < 3
                        )
                    Button("Cancel", systemImage: "xmark") {
                        model.cancelFill()
                    }
                    .labelStyle(.iconOnly)
                } else if model.fill.mode == .replace
                    && !model.fillPreview.isEmpty
                {
                    Button("Apply") { model.commitFill(model.fillPreview) }
                    Button("Cancel", systemImage: "xmark") {
                        model.cancelFill()
                    }
                    .labelStyle(.iconOnly)
                    Text("Preview")
                    ForEach(model.fillPreview.keys.sorted(), id: \.self) { i in
                        Button(model.frames[i].name) { model.previewIndex = i }
                            .tint(
                                model.previewIndex == i
                                    ? MirrorShadeTheme.highlight
                                    : MirrorShadeTheme.muted
                            )
                    }
                } else {
                    if model.fill.mode == .replace {
                        Text("Tap to preview the replacement.")
                    } else {
                        Text(LocalizedStringKey(model.layer.rawValue))
                    }
                    Text(model.fill.opacity, format: .percent)
                        .accessibilityLabel(
                            "Fill opacity"
                        )
                }
            }
            .buttonStyle(.bordered)
            .font(.subheadline)
            .frame(minHeight: 44)
        }
    }
}
