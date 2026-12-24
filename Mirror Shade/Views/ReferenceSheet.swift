import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ReferenceSheet: View {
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

    @Environment(\.dismiss) private var dismiss
    @State private var showFileImporter = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Referenzbild hinzufügen") {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(
                            "Aus Fotos wählen",
                            systemImage: "photo.on.rectangle"
                        )
                    }
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Aus Dateien wählen", systemImage: "folder")
                    }
                }
                if hasReference {
                    Section("Anzeige") {
                        Toggle("Referenz anzeigen", isOn: $visible)
                        HStack {
                            Text("Deckkraft")
                            Slider(value: $opacity, in: 0.05...1)
                            Text(
                                opacity,
                                format: .percent.precision(.fractionLength(0))
                                    .rounded(rule: .towardZero)
                            ).monospacedDigit()
                        }
                        Toggle(
                            "Über der Zeichnung anzeigen",
                            isOn: $overDrawing
                        )
                        Toggle(
                            "Beim Export mit einbetten",
                            isOn: $includeInExport
                        )
                    }
                    Section("Position, Größe, Drehung") {
                        Button {
                            dismiss()
                            onEditOnCanvas()
                        } label: {
                            Label(
                                "Auf der Canvas verschieben / skalieren / drehen",
                                systemImage: "hand.draw"
                            )
                        }
                        HStack {
                            Text("Größe")
                            Slider(value: $transform.scale, in: 0.1...3)
                            Text(String(format: "%.2f×", transform.scale))
                                .monospacedDigit().frame(width: 52)
                        }
                        HStack {
                            Text("Drehung")
                            Slider(value: $transform.rotation, in: -180...180)
                            Text("\(Int(transform.rotation))°")
                                .monospacedDigit().frame(width: 52)
                        }
                        Button(
                            "Position zurücksetzen (zentriert)",
                            systemImage: "scope"
                        ) {
                            transform = ReferenceTransform()
                        }
                        Text(
                            "Im Bearbeiten-Modus: mit einem Finger ziehen, mit zwei Fingern zoomen und drehen. Die Position wird mit dem Projekt gespeichert."
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                    Section {
                        Button(
                            "Referenzbild entfernen",
                            systemImage: "trash",
                            role: .destructive
                        ) {
                            onRemove()
                        }
                    }
                } else {
                    Section {
                        Text(
                            "Das Referenzbild wird halbtransparent über/unter deine Zeichnung gelegt – ideal zum Nachzeichnen von Charakteren, Posen oder Gegenständen. Es wird mit dem Projekt gespeichert, aber standardmäßig nicht exportiert."
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Referenzbild")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.image],
                allowsMultipleSelection: false
            ) { result in onImport(result) }
            .onChange(of: photoItem) { _, item in
                Task { await onPhoto(item) }
            }
        }
    }
}
