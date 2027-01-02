import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ReferenceSheet: View {

    @Environment(\.dismiss) private var dismiss

    @State private var showFileImporter = false
    @State private var showTransform = false
    @State private var showRemoveAlert = false
    @State private var preserveOpacity = false
    @State private var copyToEmptySide = true

    @Binding var photoItem: PhotosPickerItem?

    let hasReference: Bool

    @Binding var visible: Bool
    @Binding var opacity: Double
    @Binding var overDrawing: Bool
    @Binding var includeInExport: Bool
    @Binding var transform: ReferenceTransform

    let onImport: (Result<[URL], Error>) -> Void
    let onPhoto: (PhotosPickerItem?) async -> Void
    let onRemove: () -> Void
    let onEditOnCanvas: () -> Void
    let onApply: (ReferenceImportMode, Bool, Bool) -> Void

    var body: some View {
        NavigationStack {
            Form {
                sourceSection

                if hasReference {
                    displaySection
                    transformSection
                    importSection
                    removeSection
                } else {
                    emptyState
                }
            }
            .navigationTitle("Reference image")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.image],
                allowsMultipleSelection: false
            ) { result in
                onImport(result)
            }
            .onChange(of: photoItem) { _, item in
                Task {
                    await onPhoto(item)
                }
            }
            .alert(
                "Remove reference image?",
                isPresented: $showRemoveAlert
            ) {
                Button("Remove", role: .destructive) {
                    onRemove()
                    preserveOpacity = false
                    showTransform = false
                }

                Button("Cancel", role: .cancel) {}
            }
        }
    }

    // MARK: - Source

    private var sourceSection: some View {
        Section {
            HStack(spacing: 12) {
                PhotosPicker(
                    selection: $photoItem,
                    matching: .images
                ) {
                    sourceLabel(
                        "Photos",
                        icon: "photo.on.rectangle"
                    )
                }

                Button {
                    showFileImporter = true
                } label: {
                    sourceLabel(
                        "Files",
                        icon: "folder.fill"
                    )
                }
            }
            .buttonStyle(.plain)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }

    private func sourceLabel(
        _ title: LocalizedStringKey,
        icon: String
    ) -> some View {
        Label(title, systemImage: icon)
            .font(.subheadline.bold())
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(
                MirrorShadeTheme.button,
                in: RoundedRectangle(cornerRadius: 12)
            )
            .contentShape(Rectangle())
    }

    // MARK: - Display

    private var displaySection: some View {
        Section {
            Toggle(
                "Show reference",
                systemImage: "eye",
                isOn: $visible
            )

            sliderRow(
                "Opacity",
                icon: "circle.lefthalf.filled",
                value: $opacity,
                range: 0.05...1,
                display: opacity.formatted(
                    .percent.precision(.fractionLength(0))
                )
            )

            Toggle(
                "Above drawing",
                systemImage: "square.2.layers.3d",
                isOn: $overDrawing
            )

            Toggle(
                "Include in exports",
                systemImage: "square.and.arrow.up",
                isOn: $includeInExport
            )
        }
    }

    // MARK: - Transform

    private var transformSection: some View {
        Section {
            Button(
                "Edit on canvas",
                systemImage: "hand.draw"
            ) {
                dismiss()
                onEditOnCanvas()
            }

            DisclosureGroup(isExpanded: $showTransform) {
                sliderRow(
                    "Size",
                    icon: "arrow.up.left.and.arrow.down.right",
                    value: $transform.scale,
                    range: 0.1...3,
                    display: scaleText
                )

                sliderRow(
                    "Rotation",
                    icon: "rotate.right",
                    value: $transform.rotation,
                    range: -180...180,
                    display: rotationText
                )

                Button(
                    "Reset transform",
                    systemImage: "arrow.counterclockwise"
                ) {
                    withAnimation(.snappy) {
                        transform = ReferenceTransform()
                    }
                }

                Text(
                    "Drag with one finger. Pinch or rotate with two."
                )
                .font(.caption)
                .foregroundStyle(.secondary)

            } label: {
                HStack {
                    Label(
                        "Transform",
                        systemImage: "crop.rotate"
                    )

                    Spacer()

                    Text(verbatim: "\(scaleText) · \(rotationText)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Import

    private var importSection: some View {
        Section {
            Toggle(
                "Use current opacity",
                systemImage: "circle.lefthalf.filled",
                isOn: $preserveOpacity
            )
            Toggle(
                "Copy to empty opposite layer",
                systemImage: "square.on.square",
                isOn: $copyToEmptySide
            )

            Menu {
                ForEach(ReferenceImportMode.allCases) { mode in
                    Button {
                        onApply(mode, preserveOpacity, copyToEmptySide)
                    } label: {
                        Label(
                            mode.title,
                            systemImage: mode.symbol
                        )
                    }
                }
            } label: {
                HStack {
                    Label(
                        "Import into project",
                        systemImage: "square.and.arrow.down"
                    )

                    Spacer()

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption.bold())
                }
                .contentShape(Rectangle())
            }
        } footer: {
            Text("Keeps position, size and rotation.")
        }
    }

    // MARK: - Remove

    private var removeSection: some View {
        Section {
            Button(role: .destructive) {
                showRemoveAlert = true
            } label: {
                Label(
                    "Remove reference",
                    systemImage: "trash"
                )
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        Section {
            ContentUnavailableView(
                "No reference image",
                systemImage: "photo.on.rectangle.angled",
                description: Text(
                    "Choose an image to trace characters, poses or objects. References are saved with your project."
                )
            )
            .listRowBackground(Color.clear)
        }
    }

    // MARK: - Slider

    private func sliderRow(
        _ title: LocalizedStringKey,
        icon: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        display: String
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)

            Slider(value: value, in: range)
                .accessibilityLabel(Text(title))
                .accessibilityValue(Text(verbatim: display))

            Text(verbatim: display)
                .font(.subheadline.monospacedDigit())
                .frame(width: 54, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Formatting

    private var scaleText: String {
        transform.scale.formatted(
            .number.precision(.fractionLength(2))
        ) + "×"
    }

    private var rotationText: String {
        "\(Int(transform.rotation.rounded()))°"
    }
}
