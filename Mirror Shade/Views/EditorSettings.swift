import SwiftUI

struct EditorSettings: View {
    @Bindable var model: EditorViewModel

    var body: some View {
        NavigationStack {
            Form {
                Section("Language") {
                    Picker("Language", selection: $model.appLanguage) {
                        Text(verbatim: "Deutsch").tag("de")
                        Text(verbatim: "English").tag("en")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section("Canvas-Größe (Pixel)") {
                    HStack {
                        Text("Width")
                        Spacer()
                        TextField("1024", text: $model.widthText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 100)
                    }
                    HStack {
                        Text("Height")
                        Spacer()
                        TextField("1024", text: $model.heightText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 100)
                    }
                    Button("Größe übernehmen") { model.applyCanvasSize() }
                    Text(
                        "Die Zeichnung bleibt erhalten – Striche sind relativ zur Canvas-Größe gespeichert. Export erfolgt exakt in dieser Pixelgröße."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Presets") {
                    presetButton("Sprite 512 × 512", 512, 512)
                    presetButton("Character 1024 × 1536", 1024, 1536)
                    presetButton("Square 1024 × 1024", 1024, 1024)
                    presetButton("HD 1920 × 1080", 1920, 1080)
                    presetButton("Large 2048 × 2048", 2048, 2048)
                }
                Section("Animation") {
                    HStack {
                        Text("FPS")
                        Slider(value: $model.fps, in: 1...24, step: 1)
                        Text("\(Int(model.fps))").monospacedDigit().frame(
                            width: 30
                        )
                    }
                    Toggle(
                        "Vorherigen Frame als Ghost (Onion-Skin)",
                        isOn: $model.onionFrame
                    )
                    Toggle("Timeline anzeigen", isOn: $model.showTimeline)
                    Button(
                        "Animation-Tags verwalten …",
                        systemImage: "tag.fill"
                    ) {
                        model.showSettings = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            model.showTagManager = true
                        }
                    }
                }
                Section("Apple Pencil & Finger") {
                    Toggle(
                        "Finger-Druck-Simulation (Tempo = Breite)",
                        isOn: $model.fingerPressureSimulation
                    )
                    HStack {
                        Text("Stabilisierung")
                        Slider(value: $model.stabilization, in: 0...0.9)
                        Text(
                            model.stabilization,
                            format: .percent.precision(.fractionLength(0))
                                .rounded(rule: .towardZero)
                        )
                        .monospacedDigit().frame(width: 44)
                    }
                    Toggle(
                        "Druckstärke (Linienbreite)",
                        isOn: $model.pressureEnabled
                    )
                    Toggle(
                        "Neigung (Marker/Airbrush breiter)",
                        isOn: $model.tiltEnabled
                    )
                    HStack {
                        Text("Empfindlichkeit")
                        Slider(value: $model.pressureSensitivity, in: 0...2)
                        Text(String(format: "%.1f×", model.pressureSensitivity))
                            .monospacedDigit().frame(width: 40)
                    }
                    Text(
                        "Ohne Pencil: langsam zeichnen = breite Linie, schnell = dünne Linie. Die Stabilisierung glättet Wackler. Mit Pencil: leicht drücken = dünn, fest drücken = breit, Doppel-Tipp wechselt zum Radierer."
                    )
                    .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Darstellung & Export") {
                    Toggle(
                        "Weißer Hintergrund (statt transparent)",
                        isOn: $model.whiteBackground
                    )
                    Toggle("Spiegel-Modus", isOn: $model.mirrorMode)
                    Toggle(
                        "Andere Seite als Ghost anzeigen",
                        isOn: $model.onionSkin
                    )
                    Toggle(
                        "Referenzbild mit exportieren",
                        isOn: $model.includeReferenceInExport
                    )
                    Button("Zoom zurücksetzen") {
                        model.resetZoom()
                    }
                }
            }
            .navigationTitle("Mirror Shade")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") {
                        model.applyCanvasSize()
                        model.saveProject(explicit: false)
                        model.showSettings = false
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func presetButton(_ title: String, _ w: Int, _ h: Int) -> some View
    {
        Button(LocalizedStringKey(title)) {
            model.applyPreset(w, h)
        }
    }
}
