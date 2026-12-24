import SwiftUI

struct EditorHeader: View {
    let model: EditorViewModel

    var body: some View {
        HStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Mirror Shade").font(.subheadline.bold())
                    if model.lastSavedAt == nil {
                        Text("\(model.canvasWidth) × \(model.canvasHeight) px")
                            .font(
                                .caption2
                            )
                    } else {
                        ViewThatFits(in: .horizontal) {
                            Text("\(model.projectName) · gespeichert")
                            Text("Saved")
                        }.font(.caption2)
                    }
                }
                Image(
                    systemName: model.lastSavedAt == nil
                        ? "paintbrush.pointed.fill" : "checkmark.circle.fill"
                )
                .foregroundStyle(MirrorShadeTheme.highlight)
                .accessibilityLabel(
                    model.lastSavedAt == nil ? "Mirror Shade" : "Saved"
                )
            }
            Spacer(minLength: 0)
            iconButton(
                "arrow.uturn.backward",
                "Undo",
                disabled: model.undoStack.isEmpty
            ) { model.undo() }
            iconButton(
                "arrow.uturn.forward",
                "Redo",
                disabled: model.redoStack.isEmpty
            ) { model.redo() }
            iconButton("checkmark.circle", "Jetzt speichern") {
                model.saveProject(explicit: true)
            }
            iconButton("folder", "Projekte") { model.showProjects = true }
            iconButton("slider.horizontal.3", "Settings") {
                model.showSettings = true
            }
            exportMenu.accessibilityLabel("Export")
        }
    }

    private func iconButton(
        _ name: String,
        _ label: LocalizedStringKey,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .frame(width: 44, height: 44)
                .background(
                    MirrorShadeTheme.button,
                    in: RoundedRectangle(cornerRadius: 9)
                )
                .opacity(disabled ? 0.35 : 1)
        }
        .accessibilityLabel(Text(label))
        .disabled(disabled)
    }

    private var exportMenu: some View {
        Menu {
            Section(
                "Aktuelle Seite (\(model.localizedName(model.side.rawValue)))"
            ) {
                ForEach(ExportFormat.allCases) { format in
                    Button(format.rawValue) {
                        model.exportImage(format: format, sides: [model.side])
                    }
                }
            }
            Section("Vorder- + Rückseite") {
                Button("Beide als PNG") {
                    model.exportImage(format: .png, sides: [.front, .back])
                }
            }
            Section(
                "Animation: \(model.selectedTag?.name ?? model.localizedName("All frames")) (\(model.playbackIndices.count) Frames, \(model.localizedName(model.side.rawValue)))"
            ) {
                Button("Animiertes GIF", systemImage: "play.rectangle") {
                    model.exportGIF()
                }
                Button(
                    "Sprite-Sheet + Atlas-JSON",
                    systemImage: "square.grid.3x3"
                ) { model.exportSpriteSheet() }
                Button("Frames einzeln (PNG)", systemImage: "photo.stack") {
                    model.exportFrameSequence()
                }
                Button("HTML-Webseite mit Animation", systemImage: "globe") {
                    model.exportHTML()
                }
            }
        } label: {
            Image(systemName: "square.and.arrow.up")
                .frame(width: 44, height: 44)
                .background(
                    MirrorShadeTheme.accent.opacity(0.55),
                    in: RoundedRectangle(cornerRadius: 9)
                )
        }
    }
}
