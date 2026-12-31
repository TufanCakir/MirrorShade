import SwiftUI

struct ColorStudio: View {
    let model: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("spritePalettes") private var saved = Data()
    @State private var working: [String] = []
    @State private var name = ""
    @State private var hex = ""
    @State private var reference = false
    @State private var sample: UIImage?
    @State private var pixels: [UInt8] = []
    @State private var extracted: [String] = []
    @State private var limit = 8
    @State private var hsb = false
    @State private var showPalettes = false
    @State private var useRetro = false
    @State private var lastHue = 0.0

    private var palettes: [String: [String]] {
        (try? JSONDecoder().decode([String: [String]].self, from: saved)) ?? [:]
    }

    static func harmony(for color: Color) -> [String] {
        var h: CGFloat = 0
        var s: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(color).getHue(
            &h,
            saturation: &s,
            brightness: &b,
            alpha: &a
        )
        if b < 0.05 || s < 0.05 {
            let tones = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]
            let closest = tones.min {
                abs($0 - Double(b)) < abs($1 - Double(b))
            }
            return tones.filter { $0 != closest }.map {
                Color(white: $0).hexString
            }
        }
        return [0.5, 1.0 / 3, 2.0 / 3, 0.083, 0.917].map {
            Color(
                hue: (h + $0).truncatingRemainder(dividingBy: 1),
                saturation: s,
                brightness: b
            ).hexString
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Color studio", selection: $showPalettes) {
                    Text("Drawing color").tag(false)
                    Text("Palettes").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 6)

                Form {
                    if showPalettes {
                        paletteSections
                    } else {
                        colorSections
                    }
                    Section {
                        ViewThatFits(in: .horizontal) {
                            HStack { fillActions }
                            VStack { fillActions }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .listSectionSpacing(.compact)
            }
            .navigationTitle("Color studio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onAppear { hex = model.selectedColor.hexString }
            .task(id: reference) { await loadSample() }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var colorSections: some View {
        Section {
            DisclosureGroup("Eyedropper") {
                if model.referenceImage != nil {
                    Toggle("Reference image", isOn: $reference)
                }
                if let sample {
                    Image(uiImage: sample).resizable().interpolation(.none)
                        .scaledToFit()
                        .background(Checkerboard())
                        .overlay {
                            GeometryReader { geo in
                                Color.clear.contentShape(Rectangle())
                                    .highPriorityGesture(
                                        DragGesture(minimumDistance: 0)
                                            .onChanged { v in
                                                let x = Int(
                                                    v.location.x
                                                        / max(
                                                            1,
                                                            geo.size.width
                                                        )
                                                        * sample.size.width
                                                )
                                                let y = Int(
                                                    v.location.y
                                                        / max(
                                                            1,
                                                            geo.size.height
                                                        )
                                                        * sample.size.height
                                                )
                                                guard x >= 0, y >= 0,
                                                    x
                                                        < Int(
                                                            sample.size
                                                                .width
                                                        ),
                                                    y
                                                        < Int(
                                                            sample.size
                                                                .height
                                                        ),
                                                    let value = read(
                                                        (y
                                                            * Int(
                                                                sample.size
                                                                    .width
                                                            ) + x) * 4
                                                    )
                                                else { return }
                                                choose(value)
                                            }
                                    )
                            }
                        }
                        .frame(maxHeight: 230)
                }
            }
            ColorPicker(
                "Drawing color",
                selection: Binding(
                    get: { model.selectedColor },
                    set: {
                        model.selectedColor = $0
                        hex = $0.hexString
                    }
                ),
                supportsOpacity: false
            )
            HStack {
                TextField("HEX", text: $hex)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled().font(.body.monospaced())
                Button("Apply") { choose(hex) }
                    .disabled(
                        hex.range(
                            of: "^#?[0-9A-Fa-f]{6}$",
                            options: .regularExpression
                        ) == nil
                    )
            }
            Picker("Color model", selection: $hsb) {
                Text(verbatim: "RGB").tag(false)
                Text(verbatim: "HSB").tag(true)
            }
            .pickerStyle(.segmented)
            ForEach(0..<3, id: \.self) { i in
                let maximum = hsb ? (i == 0 ? 360 : 100) : 255
                let channel = component(i, maximum: maximum)
                HStack {
                    Text(
                        verbatim: (hsb
                            ? ["H", "S", "B"] : ["R", "G", "B"])[i]
                    )
                    .frame(width: 20)
                    Slider(
                        value: channel,
                        in: 0...Double(maximum),
                        step: 1
                    )
                    TextField(
                        value: channel,
                        format: .number.precision(.fractionLength(0))
                    ) {
                        Text(
                            verbatim: (hsb
                                ? ["H", "S", "B"] : ["R", "G", "B"])[i]
                        )
                    }
                    .keyboardType(.numberPad).monospacedDigit().frame(
                        width: 46
                    )
                    .textFieldStyle(.roundedBorder)
                }
            }
        }
        Section("Color harmony") {
            swatches(Self.harmony(for: model.selectedColor))
        }
        Section("Recent colors") {
            swatches(model.recentColors, empty: "No recent colors yet.")
        }
    }

    @ViewBuilder
    private var fillActions: some View {
        Button("Gradient") {
            model.selectBrush(.fill)
            model.fill.mode = .gradient
            if working.count >= 2 {
                model.selectedColor = Color(hex: working[0])
                model.fill.second = RGBA(
                    Color(hex: working[working.count - 1])
                )
                model.fill.threeStops = working.count >= 3
                if working.count >= 3 {
                    model.fill.middle = RGBA(
                        Color(hex: working[working.count / 2])
                    )
                }
            }
            dismiss()
        }
        Button("Replace colors") {
            model.selectBrush(.fill)
            model.fill.mode = .replace
            model.fill.scope = .all
            dismiss()
        }
    }

    @ViewBuilder
    private var paletteSections: some View {
        let retro: [String] = [
            "#19172B", "#47547A", "#A3C9B7", "#FFEFCC",
            "#C73C56", "#F69053", "#F6D55C", "#529E74",
            "#2D2554", "#603C83", "#9859A4", "#D889AC",
            "#2D6D99", "#6FCBE2", "#8C573D", "#DCAB7A",
            "#050513", "#363349", "#666677", "#B5B8C6",
            "#82283C", "#FB6171", "#FFE0A6", "#9DDA67",
            "#245B4A", "#3E8889", "#4347A1", "#928DFF",
            "#604341", "#A77C61", "#FFCCAC", "#FFF9F2",
        ]
        let colors = Array((useRetro ? retro : extracted).prefix(limit))
        Section {
            Picker("Palettes", selection: $useRetro) {
                Text("Image palette").tag(false)
                Text("Retro palette").tag(true)
            }
            .pickerStyle(.segmented)
            Picker("Colors", selection: $limit) {
                ForEach([4, 8, 16, 32], id: \.self) {
                    Text("\($0)").tag($0)
                }
            }
            .pickerStyle(.segmented)
            swatches(
                colors,
                empty: "Draw or import an image to extract colors."
            )
            Button("Use palette") { working = colors }
                .disabled(colors.isEmpty)
        }
        Section("Custom palette") {
            swatches(working)
            Button("Add current color") {
                if !working.contains(model.selectedColor.hexString) {
                    working.append(model.selectedColor.hexString)
                }
            }
            Button("Remove last color") { _ = working.popLast() }
                .disabled(working.isEmpty)
            TextField("Palette name", text: $name)
            Button("Save") {
                var values = palettes
                values[name] = working
                saved = (try? JSONEncoder().encode(values)) ?? saved
            }.disabled(
                name.trimmingCharacters(in: .whitespacesAndNewlines)
                    .isEmpty || working.isEmpty
            )
        }
        ForEach(palettes.keys.sorted(), id: \.self) { key in
            Section {
                swatches(palettes[key] ?? [])
                Button("Use palette") {
                    working = palettes[key] ?? []
                    name = key
                }
                Button("Delete", role: .destructive) {
                    var values = palettes
                    values[key] = nil
                    saved = (try? JSONEncoder().encode(values)) ?? saved
                }
            } header: {
                Text(verbatim: key)
            }
        }
    }

    @ViewBuilder
    private func swatches(
        _ colors: [String],
        empty: LocalizedStringKey = "No colors yet."
    ) -> some View {
        if colors.isEmpty {
            Text(empty).font(.subheadline).foregroundStyle(.secondary)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 36))]) {
                ForEach(Array(colors.enumerated()), id: \.offset) { _, value in
                    Button {
                        choose(value)
                    } label: {
                        Circle().fill(Color(hex: value)).frame(
                            width: 34,
                            height: 34
                        )
                        .overlay(Circle().stroke(.white.opacity(0.45)))
                    }.buttonStyle(.plain).accessibilityLabel(
                        Text(verbatim: value)
                    )
                }
            }
        }
    }

    private func component(_ index: Int, maximum: Int) -> Binding<Double> {
        func channels() -> [Double] {
            let rgba = RGBA(model.selectedColor)
            guard hsb else { return [rgba.r, rgba.g, rgba.b] }
            var h: CGFloat = 0
            var s: CGFloat = 0
            var b: CGFloat = 0
            var a: CGFloat = 0
            rgba.uiColor.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
            return [s == 0 ? lastHue : h, s, b]
        }
        return Binding(
            get: {
                min(1, max(0, channels()[index])) * Double(maximum)
            },
            set: { value in
                var values = channels()
                values[index] = min(1, max(0, value / Double(maximum)))
                if hsb {
                    lastHue = values[0]
                    model.selectedColor = Color(
                        hue: values[0],
                        saturation: values[1],
                        brightness: values[2]
                    )
                } else {
                    model.selectedColor = Color(
                        red: values[0],
                        green: values[1],
                        blue: values[2]
                    )
                }
                hex = model.selectedColor.hexString
            }
        )
    }

    private func choose(_ value: String) {
        model.selectedColor = Color(hex: value)
        hex = model.selectedColor.hexString
    }

    private func read(_ i: Int) -> String? {
        guard i >= 0, i + 3 < pixels.count, pixels[i + 3] > 0 else {
            return nil
        }
        let a = Int(pixels[i + 3])
        func component(_ c: Int) -> Int {
            min(255, (Int(pixels[i + c]) * 255 + a / 2) / a)
        }
        return String(
            format: "#%02X%02X%02X",
            component(0),
            component(1),
            component(2)
        )
    }

    private func loadSample() async {
        var settings = StudioOptions()
        settings.mode = .hitboxes
        let engine = model.studioEngine(settings, preview: true)
        let image: UIImage
        if reference, let original = model.referenceImage {
            image = original
        } else {
            guard let data = try? await engine.render(preview: true).first,
                let rendered = UIImage(data: data), !Task.isCancelled
            else { return }
            image = rendered
        }
        let scale = min(1, 512 / max(image.size.width, image.size.height))
        let w = max(1, Int(image.size.width * scale))
        let h = max(1, Int(image.size.height * scale))
        guard let cg = try? engine.engine.bitmap(nil, w, h), let data = cg.data
        else { return }
        cg.translateBy(x: 0, y: CGFloat(h))
        cg.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(cg)
        image.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
        UIGraphicsPopContext()
        guard let result = cg.makeImage() else { return }
        sample = UIImage(cgImage: result)
        pixels = Array(
            UnsafeBufferPointer(
                start: data.assumingMemoryBound(to: UInt8.self),
                count: w * h * 4
            )
        )
        var counts: [Int: Int] = [:]
        var representative: [Int: Int] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4)
        where pixels[i + 3] > 127 {
            let key =
                Int(pixels[i] >> 4) * 256 + Int(pixels[i + 1] >> 4) * 16
                + Int(pixels[i + 2] >> 4)
            counts[key, default: 0] += 1
            representative[key] = i
        }
        extracted = counts.keys.sorted {
            counts[$0, default: 0] > counts[$1, default: 0]
        }
        .prefix(32).compactMap { representative[$0].flatMap(read) }
    }
}
