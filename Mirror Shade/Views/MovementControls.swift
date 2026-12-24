import SwiftUI

struct MovementControls: View {
    @Bindable var model: EditorViewModel

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Picker("Bewegen", selection: $model.moveCharacter) {
                    Text("Viewport").tag(false)
                    Text("Character").tag(true)
                }
                .pickerStyle(.segmented)
                if model.moveCharacter {
                    Button("Ground", systemImage: "arrow.down.to.line") {
                        model.alignGround()
                    }
                    .buttonStyle(.bordered)
                    .accessibilityHint(
                        "Align the lowest painted pixel with the bottom edge."
                    )
                    .disabled(model.groundTask != nil)
                }
            }
            if model.moveCharacter {
                HStack(spacing: 6) {
                    nudge("Move left", "arrow.left", -1, 0)
                    nudge("Move up", "arrow.up", 0, -1)
                    nudge("Move down", "arrow.down", 0, 1)
                    nudge("Move right", "arrow.right", 1, 0)
                    if model.groundTask != nil { ProgressView() }
                }
                Text(
                    "Drag visible unlocked layers on this side of the current frame."
                )
                .font(.caption).foregroundStyle(MirrorShadeTheme.muted)
            }
        }
        .disabled(model.isPlaying)
    }

    private func nudge(
        _ title: LocalizedStringKey,
        _ symbol: String,
        _ x: Int,
        _ y: Int
    ) -> some View {
        Button {
            model.moveOnePixel(x: x, y: y)
        } label: {
            Image(systemName: symbol).frame(minWidth: 44, minHeight: 44)
                .background(
                    MirrorShadeTheme.button,
                    in: RoundedRectangle(cornerRadius: 10)
                )
        }
        .accessibilityLabel(Text(title))
    }
}
