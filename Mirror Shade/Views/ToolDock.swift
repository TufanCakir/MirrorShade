import SwiftUI

extension BrushKind {
    fileprivate var effectTitle: LocalizedStringKey {
        switch self {
        case .drip: "Drips"
        case .web: "Spiderweb"
        case .plasma: "Plasma"
        case .crystal: "Crystals"
        case .galaxy: "Galaxy"
        case .bubble: "Bubbles"
        case .vine: "Vines"
        case .cable: "Cables"
        case .explosion: "Explosion"
        case .specter: "Ghost pen"
        case .alien: "Alien"
        case .metal: "Metal"
        case .mushroom: "Mushrooms"
        case .stardust: "Stardust"
        case .brick: "Brickwork"
        case .fire: "Fire"
        case .ice: "Ice"
        case .smoke: "Smoke"
        case .magic: "Magic"
        case .grass: "Grass"
        case .stone: "Stone"
        case .lava: "Lava"
        case .fur: "Fur"
        case .slime: "Slime"
        case .lightning: "Lightning"
        case .pixel: "Pixel pen"
        default: "Effect brushes"
        }
    }
}

extension GameShape {
    fileprivate var title: LocalizedStringKey {
        switch self {
        case .triangle: "Triangle"
        case .circle: "Circle"
        case .ellipse: "Ellipse"
        case .square: "Square"
        case .rectangle: "Rectangle"
        case .capsule: "Capsule"
        case .diamond: "Diamond"
        case .pentagon: "Pentagon"
        case .hexagon: "Hexagon"
        case .octagon: "Octagon"
        case .star: "Star"
        case .heart: "Heart"
        case .cylinder: "Cylinder"
        case .arrow: "Arrow"
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .ellipse: "oval"
        case .cylinder: "cylinder"
        case .arrow: "arrow.up.right"
        default: rawValue
        }
    }
}

struct ToolDock: View {

    @Bindable var model: EditorViewModel
    @State private var showGameStudio = false
    @State private var showColors = false

    private static let palette: [Color] = [
        .white,
        Color(white: 0.75),
        Color(white: 0.45),
        .black,
        Color(red: 0.85, green: 0.15, blue: 0.15),
        .orange, .yellow, .green,
        .cyan, .blue, .purple,
        Color(red: 0.95, green: 0.75, blue: 0.60),
    ]

    private var isFill: Bool {
        !model.handMode && model.brush == .fill
    }

    var body: some View {
        VStack(spacing: 4) {
            tools
            if model.tiles.active {
                TileStrip(model: model)
            } else {
                controls
                if !model.handMode { colorBar }
            }
        }
        .padding(6)
        .background(
            MirrorShadeTheme.panel,
            in: RoundedRectangle(cornerRadius: 16)
        )
        .buttonStyle(.plain)
        .sheet(isPresented: $showColors) {
            ColorStudio(model: model)
                .environment(\.locale, Locale(identifier: model.appLanguage))
        }
        .sheet(isPresented: $showGameStudio) {
            GameStudio(model: model)
                .environment(\.locale, Locale(identifier: model.appLanguage))
        }
    }

    // MARK: - Tools

    private var tools: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                tool(
                    "hand.draw.fill",
                    "Move",
                    selected: model.handMode
                ) {
                    model.selectHand()
                }

                fillTool

                tool(
                    "square.grid.3x3.fill",
                    "Tiles",
                    selected: model.tiles.active
                ) {
                    if model.tiles.active {
                        model.tiles.close()
                    } else {
                        model.isPlaying = false
                        model.referenceEditMode = false
                        model.selectBrush(.ink)
                        model.tiles.open()
                    }
                }
                shapeMenu
                effectsMenu
                tool("gamecontroller.fill", "Game tools", selected: false) {
                    model.cancelFill()
                    model.isPlaying = false
                    showGameStudio = true
                }

                ForEach(BrushKind.allCases) { kind in
                    if kind != .fill && !kind.isGameTool {
                        tool(
                            kind.icon,
                            LocalizedStringKey(kind.rawValue),
                            selected: !model.handMode && !model.tiles.active
                                && model.brush == kind
                        ) {
                            model.selectBrush(kind)
                        }
                    }
                }

                tool(
                    "photo.on.rectangle.angled",
                    "Reference",
                    selected: model.referenceImage != nil
                        && model.referenceVisible,
                    showTitle: false
                ) {
                    model.showReference = true
                }

                tool(
                    "film",
                    "Frames",
                    selected: model.showTimeline,
                    showTitle: false
                ) {
                    withAnimation(.snappy) {
                        model.showTimeline.toggle()
                    }
                }
            }
        }
    }

    private var shapeMenu: some View {
        Menu {
            Toggle("Solid shape", isOn: $model.solidShape)
            Divider()
            ForEach(GameShape.allCases, id: \.self) { shape in
                Button {
                    model.selectedShape = shape
                    model.selectBrush(.shape)
                } label: {
                    Label(shape.title, systemImage: shape.symbol)
                }
            }
        } label: {
            menuLabel(
                model.selectedShape.symbol,
                model.selectedShape.title,
                active: model.brush == .shape && !model.handMode,
                fallback: "square.on.circle"
            )
        }
        .accessibilityLabel("Shapes")
    }

    private func effectButtons(_ kinds: [BrushKind]) -> some View {
        ForEach(kinds) { kind in
            Button {
                model.selectBrush(kind)
            } label: {
                Label(kind.effectTitle, systemImage: kind.icon)
            }
        }
    }

    private var effectsMenu: some View {
        Menu {
            Menu("Special brushes", systemImage: "sparkles") {
                effectButtons([
                    .drip, .web, .plasma, .crystal, .galaxy, .bubble, .vine,
                    .cable, .explosion, .specter, .alien, .metal, .mushroom,
                    .stardust, .brick,
                ])
            }
            Section("Particle brushes") {
                effectButtons([.fire, .ice, .smoke, .magic])
            }
            Section("Texture brushes") {
                effectButtons([.grass, .stone, .lava, .fur])
            }
            Divider()
            ForEach([BrushKind.slime, .lightning, .pixel], id: \.self) { kind in
                Button {
                    model.selectBrush(kind)
                } label: {
                    Label(kind.effectTitle, systemImage: kind.icon)
                }
            }
        } label: {
            menuLabel(
                model.brush.icon,
                model.brush.effectTitle,
                active: model.brush.isGameTool && model.brush != .shape
                    && !model.handMode,
                fallback: "wand.and.stars"
            )
        }
        .accessibilityLabel("Effect brushes")
    }

    private func menuLabel(
        _ icon: String,
        _ title: LocalizedStringKey,
        active: Bool,
        fallback: String
    ) -> some View {
        HStack(spacing: 4) {
            Image(systemName: active ? icon : fallback)
            if active { Text(title).font(.caption.bold()).fixedSize() }
            Image(systemName: "chevron.down").font(.caption2)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 38)
        .foregroundStyle(
            active ? MirrorShadeTheme.background : MirrorShadeTheme.text
        )
        .background(
            active ? MirrorShadeTheme.highlight : MirrorShadeTheme.button,
            in: RoundedRectangle(cornerRadius: 11)
        )
    }

    // MARK: - Fill

    private var fillTool: some View {
        HStack(spacing: 2) {
            tool(
                BrushKind.fill.icon,
                "Fill",
                selected: isFill
            ) {
                model.selectBrush(.fill)
            }
            .accessibilityHint(
                "Long press to open fill settings."
            )
            .simultaneousGesture(
                LongPressGesture().onEnded { _ in
                    openFill()
                }
            )

            iconButton(
                "chevron.down",
                "Fill tools",
                action: openFill
            )
        }
    }

    private func openFill() {
        model.selectBrush(.fill)
        model.showFill = true
    }

    // MARK: - Controls

    @ViewBuilder
    private var controls: some View {
        if model.handMode {
            MovementControls(model: model)
        } else if isFill {
            FillControls(model: model)
        } else {
            brushControls
        }
    }

    private var brushControls: some View {
        VStack(spacing: 2) {
            HStack(spacing: 8) {
                if model.brush == .shape {
                    Toggle("Solid shape", isOn: $model.solidShape)
                        .toggleStyle(.button)
                        .font(.caption)
                        .fixedSize()
                } else {
                    Image(systemName: "circle.dotted")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Slider(
                    value: $model.brushSize,
                    in: 1...160
                )
                .accessibilityLabel("Brush size")

                Text("\(Int(model.brushSize))")
                    .font(.caption.monospacedDigit())
                    .frame(width: 28, alignment: .trailing)

                iconButton(
                    model.showBrushPanel
                        ? "chevron.up"
                        : "slider.horizontal.3",
                    "Brush settings"
                ) {
                    withAnimation(.snappy) {
                        model.showBrushPanel.toggle()
                    }
                }
            }

            if model.showBrushPanel {
                sliderRow(
                    "Opacity",
                    value: $model.opacity
                )

                sliderRow(
                    "Hardness",
                    value: $model.hardness
                )

                pressureRow
            }
        }
    }

    private var pressureRow: some View {
        HStack(spacing: 8) {
            Text("Pressure / speed")
                .font(.caption)

            ProgressView(
                value: min(max(model.lastPressure, 0), 1)
            )

            percentage(model.lastPressure)
        }
    }

    // MARK: - Colors

    private var colorBar: some View {
        HStack(spacing: 6) {
            iconButton("eyedropper", "Color studio") { showColors = true }
            ColorPicker(
                "Drawing color",
                selection: $model.selectedColor,
                supportsOpacity: false
            )
            .labelsHidden()
            .frame(width: 32, height: 32)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(
                        Self.palette.indices,
                        id: \.self
                    ) { index in
                        colorButton(Self.palette[index])
                    }
                }
                .padding(.horizontal, 2)
            }

            iconButton(
                "moon.fill",
                "Shadow"
            ) {
                model.selectShadow()
            }

            iconButton(
                "sun.max.fill",
                "Highlight"
            ) {
                model.selectLight()
            }
        }
    }

    private func colorButton(_ color: Color) -> some View {
        let selected =
            model.selectedColor.hexString
            == color.hexString

        return Button {
            model.selectedColor = color
        } label: {
            Circle()
                .fill(color)
                .frame(width: 24, height: 24)
                .overlay {
                    Circle()
                        .stroke(
                            .white.opacity(0.3),
                            lineWidth: 1
                        )
                }
                .padding(3)
                .overlay {
                    if selected {
                        Circle()
                            .stroke(
                                MirrorShadeTheme.highlight,
                                lineWidth: 2
                            )
                    }
                }
                .frame(width: 32, height: 34)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Select color")
        .accessibilityValue(
            Text(verbatim: color.hexString)
        )
        .accessibilityAddTraits(
            selected ? .isSelected : []
        )
    }

    // MARK: - Components

    private func tool(
        _ icon: String,
        _ title: LocalizedStringKey,
        selected: Bool,
        showTitle: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))

                if selected && showTitle {
                    Text(title)
                        .font(.caption.bold())
                        .fixedSize()
                }
            }
            .padding(.horizontal, 9)
            .frame(minWidth: 40, minHeight: 38)
            .foregroundStyle(
                selected
                    ? MirrorShadeTheme.background
                    : MirrorShadeTheme.text
            )
            .background(
                selected
                    ? MirrorShadeTheme.highlight
                    : MirrorShadeTheme.button,
                in: RoundedRectangle(cornerRadius: 11)
            )
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(
            selected ? .isSelected : []
        )
        .help(Text(title))
        .animation(
            .snappy(duration: 0.18),
            value: selected
        )
    }

    private func iconButton(
        _ icon: String,
        _ title: LocalizedStringKey,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 34, height: 34)
                .foregroundStyle(MirrorShadeTheme.text)
                .background(
                    MirrorShadeTheme.button,
                    in: RoundedRectangle(cornerRadius: 10)
                )
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(title))
        .help(Text(title))
    }

    private func sliderRow(
        _ title: LocalizedStringKey,
        value: Binding<Double>
    ) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.caption)
                .frame(minWidth: 62, alignment: .leading)

            Slider(value: value, in: 0.05...1)
                .accessibilityLabel(Text(title))

            percentage(value.wrappedValue)
        }
    }

    private func percentage(_ value: Double) -> some View {
        Text(
            value,
            format: .percent.precision(.fractionLength(0))
        )
        .font(.caption.monospacedDigit())
        .frame(width: 42, alignment: .trailing)
    }
}
