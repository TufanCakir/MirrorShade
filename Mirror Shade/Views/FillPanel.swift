import SwiftUI

extension WarpTool {
    var title: LocalizedStringKey {
        switch self {
        case .push: "Push"
        case .bloat: "Bloat"
        case .pinch: "Pinch"
        case .twirl: "Twirl"
        case .wave: "Wave"
        case .stretch: "Stretch"
        case .squash: "Squash"
        case .ripple: "Ripple"
        case .smooth: "Smooth"
        case .reconstruct: "Reconstruct"
        case .freeze: "Freeze"
        case .thaw: "Thaw"
        case .puppet: "Puppet warp"
        case .mesh: "Mesh warp"
        }
    }
}

struct FillPanel: View {
    @Environment(\.locale) private var locale
    @Binding var settings: FillSettings
    let selection: Set<UUID>
    let toggleFrame: (UUID) -> Void
    let reset: () -> Void
    @Binding var category: UUID?
    let frames: [AnimationFrame]
    let tags: [AnimationTag]
    let hasTexture: Bool
    let mirror: Bool
    @Environment(\.dismiss) private var dismiss
    private var mode: FillMode { settings.mode }

    @State private var advanced = false

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Button("Reset", action: reset)
                Spacer()
                Text("Fill tools").font(.headline)
                Spacer()
                Button("Done") { dismiss() }.bold()
            }
            .frame(minHeight: 44)

            ScrollView {
                VStack(spacing: 10) {
                    modeGrid
                    VStack(alignment: .leading, spacing: 8) {
                        Group { hints }
                            .font(.caption)
                        if mode == .replace { frameControls }
                        if mode != .reshape {
                            basicControls
                            styleControls
                            DisclosureGroup("Advanced", isExpanded: $advanced) {
                                VStack(alignment: .leading, spacing: 8) {
                                    advancedControls
                                }
                                .padding(.top, 6)
                            }
                        }
                        if mode != .replace {
                            Toggle("Live preview", isOn: $settings.live)
                        }
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        MirrorShadeTheme.panel,
                        in: RoundedRectangle(cornerRadius: 14)
                    )
                }
            }
        }
        .padding(.horizontal, 12)
        .foregroundStyle(MirrorShadeTheme.text)
        .background(MirrorShadeTheme.background)
        .tint(MirrorShadeTheme.highlight)
        .sensoryFeedback(.selection, trigger: mode)
    }

    private var modeGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 94), spacing: 6)],
            spacing: 6
        ) {
            ForEach(FillMode.allCases, id: \.self) { item in
                let selected = item == mode
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        settings.mode = item
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.symbol).font(.body)
                        (item == .reshape
                            ? Text("Reshape contour")
                            : Text(LocalizedStringKey(item.rawValue)))
                            .font(.caption.weight(.medium))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(4)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(
                        selected
                            ? MirrorShadeTheme.background
                            : MirrorShadeTheme.text
                    )
                    .background(
                        selected
                            ? MirrorShadeTheme.highlight
                            : MirrorShadeTheme.button,
                        in: RoundedRectangle(cornerRadius: 10)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    @ViewBuilder private var hints: some View {
        if mode.samples && mode != .gradient {
            Text("Tap a region to fill it.")
        }
        if mode.path && mode != .polygon {
            Text("Trace an area to close and fill it.")
        }
        if mode == .gradient {
            Text("Drag from the start to the end of the gradient.")
        }
        if mode == .polygon {
            Text(
                "Tap to add points. Drag a point to move it. Tap the first point to close."
            )
        }
        if mode.lighting {
            Text(
                "Tap to light the painted silhouette. The angle points toward the light."
            )
        }
        if mode == .erase
            || (mode == .reshape && settings.warpTool != .freeze
                && settings.warpTool != .thaw)
            || settings.alphaLock
            || mode == .replace
        {
            Text(
                "Applying rasterizes the active layer on this side. Undo restores the original strokes."
            )
            .foregroundStyle(MirrorShadeTheme.muted)
        }
        if mode == .reshape {
            let tool = settings.warpTool ?? .push
            Picker(
                "Reshape contour",
                selection: Binding(
                    get: { settings.warpTool ?? .push },
                    set: { settings.warpTool = $0 }
                )
            ) {
                ForEach(WarpTool.allCases, id: \.self) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.menu)
            .font(.body)
            if tool != .mesh {
                slider(
                    "Brush size",
                    Binding(
                        get: { settings.warpSize ?? 0.5 },
                        set: { settings.warpSize = $0 }
                    ),
                    0.05...1
                )
            }
            if tool != .freeze && tool != .thaw {
                slider(
                    "Strength",
                    Binding(
                        get: { settings.warpStrength ?? 0.75 },
                        set: { settings.warpStrength = $0 }
                    )
                )
            }
            switch tool {
            case .puppet:
                Text(
                    "Tap to add or remove fixed pins. Drag to move nearby artwork."
                )
            case .mesh:
                Text(
                    "Drag a grid intersection to reshape the surrounding area."
                )
            case .freeze, .thaw:
                Text(
                    "Paint to protect or release areas. Blue marks protected areas."
                )
            case .twirl:
                Text("Drag left or right to change the direction of rotation.")
            case .smooth, .reconstruct:
                Text("Drag over a previous warp to smooth or restore it.")
            default:
                Text(
                    "Drag from the center of the area. Longer drags increase the effect."
                )
            }
        }
    }

    @ViewBuilder private var basicControls: some View {
        slider("Opacity", $settings.opacity)
        if mode.samples || mode == .replace {
            slider("Tolerance", $settings.tolerance)
        }
        if mode.samples {
            Toggle("Contiguous", isOn: $settings.contiguous)
            if settings.contiguous {
                slider("Close gaps", $settings.gap, 0...20)
            }
        }
        if mode.samples || mode.lighting {
            Toggle(
                "Sample visible layers",
                isOn: $settings.visible
            )
        }
    }

    @ViewBuilder private var advancedControls: some View {
        if mode != .erase {
            Toggle("Protect transparency", isOn: $settings.lock)
        }
        if mode.path {
            Toggle("Even-odd fill", isOn: $settings.evenOdd)
        }
        if mode == .mirror || (mirror && mode != .replace) {
            Toggle("Flip vertically", isOn: $settings.vertical)
        }
        if !mode.lighting && mode != .replace {
            slider(
                "Expand / shrink",
                $settings.edgeExpansion,
                -32...32
            )
            if mode != .dither {
                Toggle("Pixel art", isOn: $settings.pixel)
            }
            if !settings.crisp {
                Toggle("Antialias", isOn: $settings.smooth)
                if mode == .bucket {
                    Toggle(
                        "Soft bucket edges",
                        isOn: $settings.softBucket
                    )
                    if settings.softBucket {
                        slider(
                            "Feather",
                            $settings.edgeFeather,
                            1...32
                        )
                    }
                } else {
                    slider(
                        "Feather",
                        $settings.edgeFeather,
                        0...32
                    )
                }
            }
        }
    }

    @ViewBuilder private var frameControls: some View {
        Text(
            "Choose the new color, then tap the old color on the canvas to preview."
        )
        Picker("Frames", selection: $settings.scope) {
            ForEach(FrameScope.allCases, id: \.self) {
                Text(LocalizedStringKey($0.rawValue)).tag($0)
            }
        }
        if settings.scope == .selected {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76))]) {
                ForEach(frames) { frame in
                    Button {
                        toggleFrame(frame.id)
                    } label: {
                        Label(
                            frame.name,
                            systemImage: selection.contains(frame.id)
                                ? "checkmark.circle.fill" : "circle"
                        )
                        .frame(minHeight: 44)
                    }
                }
            }
        } else if settings.scope == .category {
            Picker("Animation category", selection: $category) {
                Text("Select").tag(nil as UUID?)
                ForEach(tags) {
                    Text($0.displayName(locale.identifier)).tag(Optional($0.id))
                }
            }
        }
    }
    @ViewBuilder private var styleControls: some View {
        if mode == .gradient {
            choice(
                "Gradient",
                ["Linear", "Radial", "Angular"],
                $settings.gradient
            )
            slider("Start opacity", $settings.startAlpha)
            Toggle("Middle stop", isOn: $settings.threeStops)
            if settings.threeStops {
                ColorPicker("Middle stop", selection: binding($settings.middle))
                slider("Stop position", $settings.midpoint, 0.01...0.99)
            }
        }
        if mode == .pattern {
            choice(
                "Pattern",
                [
                    "Stripes", "Dots", "Checkerboard", "Diagonal", "Grid",
                    "Reference texture",
                ],
                $settings.pattern
            )
            if settings.pattern == 5 && !hasTexture {
                Text("Add a reference image first.")
            }
            slider("Scale", $settings.scale, 1...128)
            slider("Spacing", $settings.spacing, 0...96)
        }
        if mode == .dither {
            Picker("Bayer", selection: $settings.matrix) {
                ForEach([2, 4, 8], id: \.self) { n in
                    Text(verbatim: "\(n) × \(n)").tag(n)
                }
            }.pickerStyle(.segmented)
            slider("Mix", $settings.mix)
        }
        if [.gradient, .pattern, .dither, .contour].contains(mode) {
            ColorPicker("Second color", selection: binding($settings.second))
        }
        if mode.lighting || mode == .pattern {
            slider("Angle", $settings.angle, 0...360)
        }
        if mode.lighting || mode == .contour {
            slider("Band width", $settings.width, 1...256)
        }
        if mode == .cel || mode == .contour {
            slider("Levels", $settings.levels, 2...12)
        }
    }
    private func binding(_ value: Binding<RGBA>) -> Binding<Color> {
        Binding(
            get: { value.wrappedValue.color },
            set: { value.wrappedValue = RGBA($0) }
        )
    }
    private func choice(
        _ title: LocalizedStringKey,
        _ items: [LocalizedStringKey],
        _ value: Binding<Int>
    ) -> some View {
        Picker(title, selection: value) {
            ForEach(items.indices, id: \.self) { i in Text(items[i]).tag(i) }
        }
    }

    private func slider(
        _ label: LocalizedStringKey,
        _ value: Binding<Double>,
        _ range: ClosedRange<Double> = 0...1
    ) -> some View {
        let percent = range.upperBound <= 1
        let formatted =
            percent
            ? value.wrappedValue.formatted(
                .percent.precision(.fractionLength(0))
            )
            : Int(value.wrappedValue).formatted()
        let control = Slider(value: value, in: range, step: percent ? 0.01 : 1)
            .accessibilityLabel(Text(label))
            .accessibilityValue(Text(verbatim: formatted))
        let number = Text(verbatim: formatted).monospacedDigit()
            .foregroundStyle(.secondary)

        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Text(label).fixedSize()
                control.frame(minWidth: 105)
                number.fixedSize().frame(minWidth: 44, alignment: .trailing)
            }
            VStack(spacing: 0) {
                HStack {
                    Text(label)
                    Spacer()
                    number
                }
                control
            }
        }
    }
}
