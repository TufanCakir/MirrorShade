import SwiftUI

struct EditorSettings: View {

    @Bindable var model: EditorViewModel

    @State private var expandedSection: SettingsSection?
    @FocusState private var focusedField: CanvasField?

    private enum SettingsSection {
        case animation
        case pencil
        case display
    }

    private enum CanvasField: Hashable {
        case width
        case height
    }

    var body: some View {
        NavigationStack {
            Form {
                languageSection
                canvasSection

                Section("Settings") {
                    animationSection
                    pencilSection
                    displaySection
                }
            }
            .navigationTitle("Mirror Shade")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .tint(MirrorShadeTheme.highlight)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        focusedField = nil
                        model.applyCanvasSize()
                        model.saveProject(explicit: false)
                        model.showSettings = false
                    }
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()

                    Button("Done") {
                        focusedField = nil
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Language

    private var languageSection: some View {
        Section {
            HStack {
                Label("Language", systemImage: "globe")

                Spacer()

                Picker("Language", selection: $model.appLanguage) {
                    Text("German").tag("de")
                    Text("English").tag("en")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 200)
            }
        }
    }

    // MARK: - Canvas

    private var canvasSection: some View {
        Section {
            HStack(spacing: 10) {
                Image(systemName: "aspectratio")
                    .foregroundStyle(MirrorShadeTheme.highlight)

                dimensionField(
                    "Width",
                    text: $model.widthText,
                    field: .width
                )

                Text("×")
                    .foregroundStyle(.secondary)

                dimensionField(
                    "Height",
                    text: $model.heightText,
                    field: .height
                )

                Text("px")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button(action: swapDimensions) {
                    Image(systemName: "arrow.left.arrow.right")
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Swap width and height")
                .help("Swap width and height")
            }

            HStack(spacing: 10) {
                presetMenu

                Button {
                    focusedField = nil
                    model.applyCanvasSize()
                } label: {
                    Label("Apply size", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            .controlSize(.regular)

        } header: {
            Text("Canvas")
        } footer: {
            Text("Strokes scale with the canvas.")
        }
    }

    private func dimensionField(
        _ title: LocalizedStringKey,
        text: Binding<String>,
        field: CanvasField
    ) -> some View {
        TextField(title, text: text)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .monospacedDigit()
            .textFieldStyle(.roundedBorder)
            .focused($focusedField, equals: field)
            .accessibilityLabel(Text(title))
    }

    private func swapDimensions() {
        let width = model.widthText

        model.widthText = model.heightText
        model.heightText = width
    }

    // MARK: - Presets

    private var presetMenu: some View {
        Menu {
            presetButton("Sprite", 512, 512)
            presetButton("Character", 1024, 1536)
            presetButton("Square", 1024, 1024)
            presetButton("HD", 1920, 1080)
            presetButton("Large", 2048, 2048)
        } label: {
            Label("Presets", systemImage: "square.grid.2x2")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
    }

    private func presetButton(
        _ title: LocalizedStringKey,
        _ width: Int,
        _ height: Int
    ) -> some View {
        Button {
            focusedField = nil
            model.applyPreset(width, height)
        } label: {
            Text(title)
            Text(verbatim: "\(width) × \(height) px")
        }
    }

    // MARK: - Animation

    private var animationSection: some View {
        DisclosureGroup(
            isExpanded: expanded(.animation)
        ) {
            sliderRow(
                "FPS",
                value: $model.fps,
                range: 1...24,
                step: 1,
                display: "\(Int(model.fps))"
            )

            Toggle(
                "Onion skin",
                isOn: $model.onionFrame
            )
            .accessibilityHint("Show the previous frame.")

            Toggle(
                "Show timeline",
                isOn: $model.showTimeline
            )

            Button(
                "Animation tags",
                systemImage: "tag.fill"
            ) {
                openTagManager()
            }
        } label: {
            sectionLabel(
                "Animation",
                icon: "film",
                detail: "\(Int(model.fps)) FPS"
            )
        }
    }

    // MARK: - Apple Pencil & Finger

    private var pencilSection: some View {
        DisclosureGroup(
            isExpanded: expanded(.pencil)
        ) {
            Toggle(
                "Finger pressure",
                isOn: $model.fingerPressureSimulation
            )
            .accessibilityHint(
                "Simulate finger pressure using drawing speed."
            )

            sliderRow(
                "Stabilization",
                value: $model.stabilization,
                range: 0...0.9,
                display: stabilizationText
            )

            Toggle(
                "Pressure controls width",
                isOn: $model.pressureEnabled
            )

            Toggle(
                "Pencil tilt",
                isOn: $model.tiltEnabled
            )
            .accessibilityHint(
                "Tilt to widen marker and airbrush strokes."
            )

            sliderRow(
                "Sensitivity",
                value: $model.pressureSensitivity,
                range: 0...2,
                display: sensitivityText
            )

            Text(
                "Draw slowly for wider lines. Stabilization smooths shaky strokes."
            )
            .font(.caption)
            .foregroundStyle(.secondary)

        } label: {
            sectionLabel(
                "Apple Pencil & Finger",
                icon: "applepencil",
                detail: stabilizationText
            )
        }
    }

    // MARK: - Display & Export

    private var displaySection: some View {
        DisclosureGroup(
            isExpanded: expanded(.display)
        ) {
            Toggle(
                "White background",
                isOn: $model.whiteBackground
            )

            Toggle(
                "Mirror mode",
                isOn: $model.mirrorMode
            )

            Toggle(
                "Ghost mode",
                isOn: $model.onionSkin
            )
            .accessibilityHint(
                "Show the other side as a ghost."
            )

            Toggle(
                "Export reference",
                isOn: $model.includeReferenceInExport
            )

            Button(
                "Reset zoom",
                systemImage: "arrow.counterclockwise"
            ) {
                model.resetZoom()
            }
        } label: {
            sectionLabel(
                "Display & export",
                icon: "rectangle.on.rectangle"
            )
        }
    }

    // MARK: - Components

    private func sectionLabel(
        _ title: LocalizedStringKey,
        icon: String,
        detail: String? = nil
    ) -> some View {
        HStack {
            Label {
                Text(title)
                    .font(.subheadline.weight(.medium))
            } icon: {
                Image(systemName: icon)
                    .foregroundStyle(MirrorShadeTheme.highlight)
            }

            Spacer()

            if let detail {
                Text(verbatim: detail)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func sliderRow(
        _ title: LocalizedStringKey,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double? = nil,
        display: String
    ) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.subheadline)

            if let step {
                Slider(
                    value: value,
                    in: range,
                    step: step
                ) {
                    Text(title)
                }
            } else {
                Slider(value: value, in: range) {
                    Text(title)
                }
            }

            Text(verbatim: display)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, alignment: .trailing)
        }
    }

    // MARK: - Expansion

    private func expanded(
        _ section: SettingsSection
    ) -> Binding<Bool> {
        Binding(
            get: {
                expandedSection == section
            },
            set: { isExpanded in
                focusedField = nil

                withAnimation(.snappy(duration: 0.2)) {
                    expandedSection = isExpanded ? section : nil
                }
            }
        )
    }

    // MARK: - Formatting

    private var stabilizationText: String {
        model.stabilization.formatted(
            .percent.precision(.fractionLength(0))
        )
    }

    private var sensitivityText: String {
        model.pressureSensitivity.formatted(
            .number.precision(.fractionLength(1))
        ) + "×"
    }

    // MARK: - Actions

    private func openTagManager() {
        model.showSettings = false

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            model.showTagManager = true
        }
    }
}
