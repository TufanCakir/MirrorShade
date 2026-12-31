import SwiftUI

struct TagManagerSheet: View {
    @Environment(\.locale) private var locale

    @Environment(\.dismiss) private var dismiss

    @Binding var tags: [AnimationTag]

    let frameCounts: [UUID: Int]
    let frameCount: Int
    let globalFPS: Double

    @Binding var selectedTagID: UUID?

    let onCreate: (String) -> UUID?
    let onApplyRange: (UUID, Int, Int) -> Void
    let onDeleteTag: (UUID) -> Void

    @State private var newTagName = ""
    @State private var expandedTagID: UUID?
    @State private var rangeTagID: UUID?
    @State private var rangeStart = 1
    @State private var rangeEnd = 1
    @State private var showRange = false
    @State private var pendingDeletion: UUID?

    private static let presets = [
        "Crouch", "Dash", "Block",
        "Cast", "Win", "Fall",
    ]

    private var maxFrame: Int {
        max(frameCount, 1)
    }

    private var trimmedName: String {
        newTagName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                createSection
                rangeSection
                tagsSection
            }
            .navigationTitle("Animation tags")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .onAppear {
                rangeEnd = maxFrame
                rangeTagID = selectedTagID ?? tags.first?.id
            }
            .onChange(of: frameCount) {
                rangeStart = min(rangeStart, maxFrame)
                rangeEnd = min(rangeEnd, maxFrame)
            }
            .alert(
                "Delete tag?",
                isPresented: deletionPresented
            ) {
                Button("Delete", role: .destructive) {
                    deleteTag()
                }

                Button("Cancel", role: .cancel) {
                    pendingDeletion = nil
                }
            } message: {
                Text("This action removes the selected animation tag.")
            }
        }
    }

    // MARK: - Create

    private var createSection: some View {
        Section("New tag") {
            HStack {
                TextField(
                    "Name, e.g. Special Attack",
                    text: $newTagName
                )
                .submitLabel(.done)
                .onSubmit {
                    addTag(trimmedName)
                }

                Button {
                    addTag(trimmedName)
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.borderless)
                .disabled(!canCreate(trimmedName))
                .accessibilityLabel("Add tag")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Self.presets, id: \.self) { name in
                        Button {
                            addTag(name)
                        } label: {
                            Text(LocalizedStringKey(name))
                                .font(.caption.bold())
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                                .background(
                                    MirrorShadeTheme.button,
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(!canCreate(name))
                        .opacity(canCreate(name) ? 1 : 0.4)
                    }
                }
            }
        }
    }

    // MARK: - Frame Range

    private var rangeSection: some View {
        Section {
            DisclosureGroup(isExpanded: $showRange) {
                Picker("Tag", selection: $rangeTagID) {
                    Text("Select").tag(UUID?.none)

                    ForEach(tags) { tag in
                        Text(tag.displayName(locale.identifier))
                            .tag(Optional(tag.id))
                    }
                }

                Stepper(
                    "From frame \(rangeStart)",
                    value: $rangeStart,
                    in: 1...maxFrame
                )
                .onChange(of: rangeStart) {
                    rangeEnd = max(rangeStart, rangeEnd)
                }

                Stepper(
                    "To frame \(rangeEnd)",
                    value: $rangeEnd,
                    in: rangeStart...maxFrame
                )

                Button {
                    guard let rangeTagID else { return }

                    onApplyRange(
                        rangeTagID,
                        rangeStart,
                        rangeEnd
                    )

                    withAnimation(.snappy) {
                        showRange = false
                    }
                } label: {
                    HStack {
                        Label(
                            "Apply to range",
                            systemImage: "checkmark.circle"
                        )

                        Spacer()

                        Text("\(rangeEnd - rangeStart + 1)")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.borderless)
                .disabled(
                    rangeTagID == nil || frameCount == 0
                )

                Text(
                    "Touch and hold a frame to assign an individual tag."
                )
                .font(.caption)
                .foregroundStyle(.secondary)

            } label: {
                Label(
                    "Assign frame range",
                    systemImage: "film"
                )
            }
        }
    }

    // MARK: - Tags

    private var tagsSection: some View {
        Section {
            if tags.isEmpty {
                ContentUnavailableView(
                    "No tags",
                    systemImage: "tag",
                    description: Text(
                        "Create a tag to organize your animations."
                    )
                )
            } else {
                ForEach($tags) { $tag in
                    tagRow($tag)
                        .swipeActions {
                            Button(role: .destructive) {
                                pendingDeletion = tag.id
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
            }
        } header: {
            HStack {
                Text("Animation tags")

                Spacer()

                Text("\(tags.count)")
                    .monospacedDigit()
            }
        }
    }

    private func tagRow(
        _ tag: Binding<AnimationTag>
    ) -> some View {
        DisclosureGroup(
            isExpanded: expandedBinding(tag.id.wrappedValue)
        ) {
            tagEditor(tag)
        } label: {
            tagSummary(tag.wrappedValue)
        }
    }

    // MARK: - Summary

    private func tagSummary(
        _ tag: AnimationTag
    ) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(tag.color)
                .frame(width: 12, height: 12)

            Text(tag.displayName(locale.identifier))
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)

            Spacer(minLength: 4)

            if tag.loop {
                Image(systemName: "repeat")
                    .accessibilityLabel("Loop")
            }

            if tag.pingPong {
                Image(systemName: "arrow.left.arrow.right")
                    .accessibilityLabel("Ping-pong")
            }

            Label(
                "\(frameCounts[tag.id] ?? 0)",
                systemImage: "square.stack"
            )
            .monospacedDigit()

            Text("\(Int(tag.fps ?? globalFPS)) FPS")
                .monospacedDigit()
                .foregroundStyle(
                    tag.fps == nil
                        ? Color.secondary
                        : MirrorShadeTheme.highlight
                )
        }
        .font(.caption)
    }

    // MARK: - Tag Editor

    private func tagEditor(
        _ tag: Binding<AnimationTag>
    ) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ColorPicker(
                    "Select color",
                    selection: colorBinding(tag),
                    supportsOpacity: false
                )
                .labelsHidden()

                TextField("Name", text: tag.name)
                    .textFieldStyle(.roundedBorder)

                Button(role: .destructive) {
                    pendingDeletion = tag.wrappedValue.id
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Delete tag")
            }

            Toggle(isOn: tag.loop) {
                Label("Loop", systemImage: "repeat")
            }

            Toggle(isOn: tag.pingPong) {
                Label(
                    "Ping-pong",
                    systemImage: "arrow.left.arrow.right"
                )
            }

            Toggle(isOn: fpsEnabledBinding(tag)) {
                Label(
                    "Custom FPS",
                    systemImage: "speedometer"
                )
            }

            if tag.wrappedValue.fps != nil {
                fpsSlider(tag)
            }
        }
        .font(.subheadline)
        .padding(.vertical, 6)
    }

    // MARK: - FPS

    private func fpsSlider(
        _ tag: Binding<AnimationTag>
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "tortoise.fill")
                .foregroundStyle(.secondary)

            Slider(
                value: fpsBinding(tag),
                in: 1...24,
                step: 1
            )
            .accessibilityLabel("Frames per second")

            Image(systemName: "hare.fill")
                .foregroundStyle(.secondary)

            Text("\(Int(tag.wrappedValue.fps ?? globalFPS))")
                .font(.subheadline.bold().monospacedDigit())
                .frame(width: 26)
        }
    }

    // MARK: - Actions

    private func canCreate(_ name: String) -> Bool {
        !name.isEmpty
            && !tags.contains {
                $0.name.localizedCaseInsensitiveCompare(name)
                    == .orderedSame
            }
    }

    private func addTag(_ name: String) {
        guard canCreate(name),
            let id = onCreate(name)
        else { return }

        rangeTagID = id
        newTagName = ""

        withAnimation(.snappy) {
            expandedTagID = id
        }
    }

    private func deleteTag() {
        guard let id = pendingDeletion else { return }

        if expandedTagID == id {
            expandedTagID = nil
        }

        if selectedTagID == id {
            selectedTagID = nil
        }

        if rangeTagID == id {
            rangeTagID = tags.first { $0.id != id }?.id
        }

        onDeleteTag(id)
        pendingDeletion = nil
    }

    // MARK: - Bindings

    private func expandedBinding(
        _ id: UUID
    ) -> Binding<Bool> {
        Binding(
            get: { expandedTagID == id },
            set: { expandedTagID = $0 ? id : nil }
        )
    }

    private func colorBinding(
        _ tag: Binding<AnimationTag>
    ) -> Binding<Color> {
        Binding(
            get: { tag.wrappedValue.color },
            set: { tag.wrappedValue.colorHex = $0.hexString }
        )
    }

    private func fpsEnabledBinding(
        _ tag: Binding<AnimationTag>
    ) -> Binding<Bool> {
        Binding(
            get: { tag.wrappedValue.fps != nil },
            set: {
                tag.wrappedValue.fps =
                    $0
                    ? min(max(globalFPS, 1), 24)
                    : nil
            }
        )
    }

    private func fpsBinding(
        _ tag: Binding<AnimationTag>
    ) -> Binding<Double> {
        Binding(
            get: { tag.wrappedValue.fps ?? globalFPS },
            set: { tag.wrappedValue.fps = $0 }
        )
    }

    private var deletionPresented: Binding<Bool> {
        Binding(
            get: { pendingDeletion != nil },
            set: {
                if !$0 {
                    pendingDeletion = nil
                }
            }
        )
    }
}
