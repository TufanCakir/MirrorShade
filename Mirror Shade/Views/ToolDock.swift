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
        EditorDock {
            tools
            if model.tiles.active {
                TileStrip(model: model)
            } else {
                controls
                if !model.handMode { colorBar }
            }
        }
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

    private func selected(_ kind: BrushKind) -> Bool {
        !model.handMode && !model.tiles.active && model.brush == kind
    }

    private var tools: some View {
        HStack(spacing: MirrorShadeTheme.toolSpacing) {
            tool("hand.draw.fill", "Move", selected: model.handMode) {
                model.selectHand()
            }
            tool(BrushKind.ink.icon, "Ink", selected: selected(.ink)) {
                model.selectBrush(.ink)
            }
            brushMenu
            tool(BrushKind.eraser.icon, "Eraser", selected: selected(.eraser)) {
                model.selectBrush(.eraser)
            }
            fillTool
            shapeMenu
            moreMenu
        }
    }

    private var brushMenu: some View {
        let kind = model.brush
        let active =
            selected(kind) && ![.ink, .eraser, .fill, .shape].contains(kind)
        return Menu {
            ForEach(BrushKind.allCases) { brush in
                if !brush.isGameTool && brush != .fill && brush != .eraser {
                    Button {
                        model.selectBrush(brush)
                    } label: {
                        Label(
                            LocalizedStringKey(brush.rawValue),
                            systemImage: brush.icon
                        )
                    }
                }
            }
            Divider()
            effectsMenu
        } label: {
            toolIcon(
                active ? kind.icon : "pencil.and.scribble",
                selected: active,
                menu: true
            )
        }
        .accessibilityLabel("Brushes")
        .accessibilityValue(
            active ? Text(LocalizedStringKey(kind.rawValue)) : Text("")
        )
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var moreMenu: some View {
        Menu {
            Button(
                "Fill tools",
                systemImage: BrushKind.fill.icon,
                action: openFill
            )
            Button("Reference", systemImage: "photo.on.rectangle.angled") {
                model.showReference = true
            }
            Toggle(
                "Frames",
                systemImage: "film",
                isOn: $model.showTimeline.animation(.snappy)
            )
            Divider()
            Button(
                "Tiles",
                systemImage: model.tiles.active
                    ? "checkmark" : "square.grid.3x3.fill"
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
            Button("Game tools", systemImage: "gamecontroller.fill") {
                model.cancelFill()
                model.isPlaying = false
                showGameStudio = true
            }
        } label: {
            toolIcon(
                model.tiles.active ? "square.grid.3x3.fill" : "ellipsis",
                selected: model.tiles.active
            )
        }
        .accessibilityLabel("More tools")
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
            toolIcon(
                selected(.shape)
                    ? model.selectedShape.symbol : "square.on.circle",
                selected: selected(.shape),
                menu: true
            )
        }
        .accessibilityLabel("Shapes")
        .accessibilityAddTraits(selected(.shape) ? .isSelected : [])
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
            Label("Effect brushes", systemImage: "wand.and.stars")
        }
    }

    private var fillTool: some View {
        tool(BrushKind.fill.icon, "Fill", selected: isFill) {
            if isFill { openFill() } else { model.selectBrush(.fill) }
        }
        .accessibilityHint("Long press to open fill settings.")
        .simultaneousGesture(
            LongPressGesture().onEnded { _ in openFill() }
        )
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
                HStack(spacing: MirrorShadeTheme.toolSpacing) {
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

    private func toolIcon(_ icon: String, selected: Bool, menu: Bool = false)
        -> some View
    {
        Image(systemName: icon)
            .font(.body.weight(.medium))
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay(alignment: .bottomTrailing) {
                if menu {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                        .padding(4)
                }
            }
            .studioTool(selected: selected)
    }

    private func tool(
        _ icon: String,
        _ title: LocalizedStringKey,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            toolIcon(icon, selected: selected)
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
