import SwiftUI

struct MovementControls: View {

    @Bindable var model: EditorViewModel

    private var isAligning: Bool {
        model.groundTask != nil
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                modePicker
                    .frame(minWidth: 180)

                if model.moveCharacter {
                    movementButtons
                }
            }

            VStack(spacing: 4) {
                modePicker

                if model.moveCharacter {
                    movementButtons
                }
            }
        }
        .disabled(model.isPlaying)
        .animation(
            .snappy(duration: 0.18),
            value: model.moveCharacter
        )
    }

    // MARK: - Mode

    private var modePicker: some View {
        Picker(
            "Move",
            selection: Binding(
                get: {
                    model.moveCharacter ? (model.moveSingleLayer ? 2 : 1) : 0
                },
                set: { mode in
                    model.moveSingleLayer = mode == 2
                    model.moveCharacter = mode != 0
                }
            )
        ) {
            Text("Viewport").tag(0)
            Text("Character").tag(1)
            Text("Layer").tag(2)
        }
        .pickerStyle(.segmented)
        .accessibilityHint(
            "Move the viewport or visible unlocked layers."
        )
        .help(
            "Drag visible unlocked layers on this side of the current frame."
        )
    }

    // MARK: - Movement

    private var movementButtons: some View {
        HStack(spacing: 4) {
            nudge("Move left", "arrow.left", -1, 0)
            nudge("Move up", "arrow.up", 0, -1)
            nudge("Move down", "arrow.down", 0, 1)
            nudge("Move right", "arrow.right", 1, 0)

            groundButton
        }
        .buttonStyle(.plain)
        .disabled(isAligning)
    }

    private func nudge(
        _ title: LocalizedStringKey,
        _ icon: String,
        _ x: Int,
        _ y: Int
    ) -> some View {
        Button {
            model.moveOnePixel(x: x, y: y)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(MirrorShadeTheme.text)
                .frame(width: 36, height: 34)
                .background(
                    MirrorShadeTheme.button,
                    in: RoundedRectangle(cornerRadius: 10)
                )
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(title))
        .help(Text(title))
    }

    // MARK: - Ground Alignment

    private var groundButton: some View {
        Button {
            model.alignGround()
        } label: {
            ZStack {
                if isAligning {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "arrow.down.to.line")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(MirrorShadeTheme.highlight)
                }
            }
            .frame(width: 36, height: 34)
            .background(
                MirrorShadeTheme.accent.opacity(0.20),
                in: RoundedRectangle(cornerRadius: 10)
            )
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Ground")
        .accessibilityHint(
            "Align the lowest painted pixel with the bottom edge."
        )
        .help("Align to ground")
    }
}
