import SwiftUI

struct EditorHeader<StudioActions: View>: View {

    let model: EditorViewModel
    @Binding var showStudio: Bool
    @ViewBuilder let studioActions: () -> StudioActions

    private var hasSaved: Bool {
        model.lastSavedAt != nil && !model.hasUnsavedChanges
    }

    private var projectTitle: String {
        model.currentProjectID != nil && !model.projectName.isEmpty
            ? model.projectName
            : "Mirror Shade"
    }

    private var canvasSize: String {
        "\(model.canvasWidth) × \(model.canvasHeight) px"
    }

    private var sideName: String {
        model.localizedName(model.side.rawValue)
    }

    private var animationName: String {
        model.selectedTag?.displayName(model.appLanguage)
            ?? model.localizedName("All frames")
    }

    var body: some View {
        HStack(spacing: 0) {
            projectInfo

            Spacer(minLength: 2)

            if showStudio {
                studioActions()
            } else {
                historyControls
                projectControls
                exportMenu
            }
            if #available(iOS 18.0, *) {
                Button {
                    if !showStudio && model.isPlaying {
                        model.isPlaying = false
                    }
                    showStudio.toggle()
                } label: {
                    Text(showStudio ? "2D" : "3D")
                        .font(.subheadline.bold())
                        .foregroundStyle(MirrorShadeTheme.highlight)
                        .frame(width: 36, height: 34)
                        .background(
                            MirrorShadeTheme.accent.opacity(0.25),
                            in: RoundedRectangle(cornerRadius: 10)
                        )
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(
                    showStudio ? "Back to drawing" : "3D Studio"
                )
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(MirrorShadeTheme.text)
    }

    // MARK: - Project Information

    private var projectInfo: some View {
        ViewThatFits(in: .horizontal) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(verbatim: projectTitle)
                        .font(.subheadline.bold())
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: 180, alignment: .leading)

                    if hasSaved {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                            .foregroundStyle(MirrorShadeTheme.highlight)
                            .accessibilityLabel("Saved")
                    }
                }

                Text(verbatim: canvasSize)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(MirrorShadeTheme.muted)
                    .fixedSize()
            }

            statusIcon
        }
        .accessibilityElement(children: .combine)
    }

    private var statusIcon: some View {
        Image(
            systemName: hasSaved
                ? "checkmark.circle.fill"
                : "paintbrush.pointed.fill"
        )
        .font(.system(size: 18, weight: .medium))
        .foregroundStyle(MirrorShadeTheme.highlight)
        .contentTransition(.symbolEffect(.replace))
        .accessibilityLabel(
            model.hasUnsavedChanges
                ? Text("Unsaved changes")
                : (hasSaved ? Text("Saved") : Text("Mirror Shade"))
        )
        .accessibilityValue(Text(verbatim: canvasSize))
    }

    // MARK: - History

    @ViewBuilder
    private var historyControls: some View {
        iconButton(
            "arrow.uturn.backward",
            "Undo",
            disabled: model.undoStack.isEmpty
        ) {
            model.undo()
        }

        iconButton(
            "arrow.uturn.forward",
            "Redo",
            disabled: model.redoStack.isEmpty
        ) {
            model.redo()
        }
    }

    // MARK: - Project Controls

    @ViewBuilder
    private var projectControls: some View {
        iconButton("checkmark.circle", "Save now") {
            model.saveProject(explicit: true)
        }

        iconButton("folder", "Projects") {
            model.showProjects = true
        }

        iconButton("slider.horizontal.3", "Settings") {
            model.showSettings = true
        }
    }

    // MARK: - Export

    private var exportMenu: some View {
        Menu {
            imageExports
            animationExports
            Button("SpriteKit atlas (ZIP)", systemImage: "square.stack.3d.up") {
                model.exportAssetPack(spriteKit: true)
            }
            .disabled(model.packingAssets)
            Button("Game asset pack (ZIP)", systemImage: "archivebox") {
                model.exportAssetPack()
            }
            .disabled(model.packingAssets)
            Button("ZIP without white background", systemImage: "eraser") {
                model.exportAssetPack(removeWhite: true)
            }
            .disabled(model.packingAssets)
        } label: {
            if model.packingAssets {
                ProgressView().frame(width: 44, height: 44)
            } else {
                icon("square.and.arrow.up", highlighted: true)
            }
        }
        .accessibilityLabel("Export")
        .help("Export")

    }

    @ViewBuilder
    private var imageExports: some View {
        Section("Current side (\(sideName))") {
            Menu("App icon (1024 × 1024 PNG)", systemImage: "app.dashed") {
                Button("White background") {
                    model.exportAppIcon(background: .white)
                }
                Button("Selected color as background") {
                    model.exportAppIcon(
                        background: UIColor(model.selectedColor)
                    )
                }
            }
            ForEach(ExportFormat.allCases) { format in
                Button {
                    model.exportImage(
                        format: format,
                        sides: [model.side]
                    )
                } label: {
                    Label(format.rawValue, systemImage: "photo")
                }
            }
        }

        Section("Front and back") {
            Button("3D texture atlas (PNG)", systemImage: "rectangle.split.2x1")
            {
                model.exportTextureAtlas()
            }
            Button("Both as PNG", systemImage: "photo.on.rectangle") {
                model.exportImage(
                    format: .png,
                    sides: [.front, .back]
                )
            }
        }
    }

    private var animationExports: some View {
        Section(
            "Animation: \(animationName) (\(model.playbackIndices.count) frames, \(sideName))"
        ) {
            Button("Animated GIF", systemImage: "play.rectangle") {
                model.exportGIF()
            }

            Button(
                "Sprite sheet + JSON atlas",
                systemImage: "square.grid.3x3"
            ) {
                model.exportSpriteSheet()
            }

            Button(
                "Individual frames (PNG)",
                systemImage: "photo.stack"
            ) {
                model.exportFrameSequence()
            }

            Button("Animated HTML page", systemImage: "globe") {
                model.exportHTML()
            }
        }
    }

    // MARK: - Components

    private func iconButton(
        _ symbol: String,
        _ title: LocalizedStringKey,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            icon(symbol)
                .opacity(disabled ? 0.3 : 1)
        }
        .disabled(disabled)
        .accessibilityLabel(Text(title))
        .help(Text(title))
        .animation(
            .easeOut(duration: 0.15),
            value: disabled
        )
    }

    private func icon(
        _ symbol: String,
        highlighted: Bool = false
    ) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(
                highlighted
                    ? MirrorShadeTheme.highlight
                    : MirrorShadeTheme.text
            )
            .frame(width: 36, height: 34)
            .background(
                highlighted
                    ? MirrorShadeTheme.accent.opacity(0.25)
                    : MirrorShadeTheme.button,
                in: RoundedRectangle(cornerRadius: 10)
            )
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}
