import SwiftUI

struct TagManagerSheet: View {
    @Binding var tags: [AnimationTag]
    let frameCounts: [UUID: Int]
    let frameCount: Int
    let globalFPS: Double
    @Binding var selectedTagID: UUID?
    let onCreate: (String) -> UUID?
    let onApplyRange: (UUID, Int, Int) -> Void
    let onDeleteTag: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var newTagName = ""
    @State private var rangeTagID: UUID?
    @State private var rangeStart = 1
    @State private var rangeEnd = 1

    private let presetNames = [
        "Crouch", "Dash", "Block", "Cast", "Win", "Fall",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Neuer Tag") {
                    HStack {
                        TextField(
                            "Name, z. B. Special Attack",
                            text: $newTagName
                        )
                        Button("Hinzufügen") { addTag(name: newTagName) }
                            .disabled(
                                newTagName.trimmingCharacters(in: .whitespaces)
                                    .isEmpty
                            )
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(presetNames, id: \.self) { name in
                                Button(name) { addTag(name: name) }
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 10).frame(height: 28)
                                    .background(
                                        MirrorShadeTheme.button,
                                        in: Capsule()
                                    )
                                    .disabled(tags.contains { $0.name == name })
                            }
                        }
                    }
                }

                Section("Frame-Bereich zuweisen") {
                    Picker("Tag", selection: $rangeTagID) {
                        Text("Bitte wählen").tag(UUID?.none)
                        ForEach(tags) { tag in
                            Text(tag.name).tag(Optional(tag.id))
                        }
                    }
                    Stepper(
                        "Von Frame \(rangeStart)",
                        value: $rangeStart,
                        in: 1...max(frameCount, 1)
                    )
                    Stepper(
                        "Bis Frame \(rangeEnd)",
                        value: $rangeEnd,
                        in: 1...max(frameCount, 1)
                    )
                    Button("Auf Bereich anwenden") {
                        if let rangeTagID {
                            onApplyRange(rangeTagID, rangeStart, rangeEnd)
                        }
                    }
                    .disabled(rangeTagID == nil)
                    Text(
                        "Beispiel: Frames 1–4 = Idle, 5–12 = Walk, 13–18 = Attack. Einzelne Frames kannst du auch per langem Druck auf die Frame-Vorschau zuweisen."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }

                Section("Tags bearbeiten") {
                    ForEach($tags) { $tag in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                ColorPicker(
                                    "",
                                    selection: colorBinding(for: $tag),
                                    supportsOpacity: false
                                )
                                .labelsHidden()
                                .frame(width: 34)
                                TextField("Name", text: $tag.name)
                                    .font(.headline)
                                Text("\(frameCounts[tag.id] ?? 0) Frame(s)")
                                    .font(.caption).foregroundStyle(.secondary)
                                Button(role: .destructive) {
                                    onDeleteTag(tag.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                            }
                            Toggle("Loop (wiederholen)", isOn: $tag.loop)
                            Toggle(
                                "Ping-Pong (vor und zurück)",
                                isOn: $tag.pingPong
                            )
                            Toggle(
                                "Eigene FPS",
                                isOn: fpsEnabledBinding(for: $tag)
                            )
                            if tag.fps != nil {
                                HStack {
                                    Text("FPS")
                                    Slider(
                                        value: fpsBinding(for: $tag),
                                        in: 1...24,
                                        step: 1
                                    )
                                    Text("\(Int(tag.fps ?? globalFPS))")
                                        .monospacedDigit()
                                        .frame(width: 30)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Animation-Tags")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .onAppear {
                rangeEnd = max(frameCount, 1)
                rangeTagID = selectedTagID ?? tags.first?.id
            }
        }
    }

    private func addTag(name: String) {
        guard let id = onCreate(name) else { return }
        rangeTagID = id
        newTagName = ""
    }

    private func colorBinding(for tag: Binding<AnimationTag>) -> Binding<Color>
    {
        Binding(
            get: { tag.wrappedValue.color },
            set: { tag.wrappedValue.colorHex = $0.hexString }
        )
    }

    private func fpsEnabledBinding(for tag: Binding<AnimationTag>) -> Binding<
        Bool
    > {
        Binding(
            get: { tag.wrappedValue.fps != nil },
            set: { tag.wrappedValue.fps = $0 ? globalFPS : nil }
        )
    }

    private func fpsBinding(for tag: Binding<AnimationTag>) -> Binding<Double> {
        Binding(
            get: { tag.wrappedValue.fps ?? globalFPS },
            set: { tag.wrappedValue.fps = $0 }
        )
    }
}
