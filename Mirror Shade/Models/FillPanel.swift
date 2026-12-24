//
//  FillPanel.swift
//  Mirror Shade
//
//  Created by Tufan Cakir on 24.12.26.
//

import SwiftUI

enum MirrorShadeTheme {
    static let background = Color(hex: "#0D0D14")
    static let panel = Color(hex: "#1A1A24")
    static let button = Color(hex: "#2A2A38")
    static let accent = Color(hex: "#8B5CF6")
    static let highlight = Color(hex: "#B69AFF")
    static let text = Color(hex: "#F5F5FA")
    static let muted = Color(hex: "#A6A6B8")
    static let divider = Color(hex: "#343445")
}

struct FillPanel: View {
    @Binding var settings: FillSettings
    @Binding var selection: Set<UUID>
    @Binding var category: UUID?
    let frames: [AnimationFrame]
    let tags: [AnimationTag]
    let hasTexture: Bool
    let mirror: Bool
    @Environment(\.dismiss) private var dismiss
    private var mode: FillMode { settings.mode }

    var body: some View {
        VStack {
            HStack {
                Text("Fill tools").font(.headline)
                Spacer()
                Button("Reset") { settings = FillSettings(mode: mode) }
                Button("Fertig") { dismiss() }.bold()
            }
            .padding(.vertical, 8)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100))]) {
                    ForEach(FillMode.allCases, id: \.self) { item in
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
                                settings.mode = item
                            }
                        } label: {
                            VStack {
                                Image(systemName: item.symbol).font(.title3)
                                Text(LocalizedStringKey(item.rawValue)).font(
                                    .caption.bold()
                                )
                            }
                            .frame(maxWidth: .infinity, minHeight: 68)
                            .padding(.vertical, 4)
                            .foregroundStyle(
                                mode == item
                                    ? MirrorShadeTheme.background
                                    : MirrorShadeTheme.text
                            )
                            .background(
                                mode == item
                                    ? MirrorShadeTheme.highlight
                                    : MirrorShadeTheme.button,
                                in: RoundedRectangle(cornerRadius: 12)
                            )
                        }
                        .accessibilityAddTraits(mode == item ? .isSelected : [])
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    if mode == .replace { frameControls }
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
                    if mode == .erase || settings.alphaLock || mode == .replace
                    {
                        Text(
                            "Applying rasterizes the active layer on this side. Undo restores the original strokes."
                        )
                        .foregroundStyle(MirrorShadeTheme.muted)
                    }
                    slider("Deckkraft", $settings.opacity)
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
                        Toggle("Sample visible layers", isOn: $settings.visible)
                    }
                    styleControls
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
                        slider("Expand / shrink", $settings.edgeExpansion, -32...32)
                        if mode != .dither {
                            Toggle("Pixel art", isOn: $settings.pixel)
                        }
                        if !settings.crisp {
                            Toggle("Antialias", isOn: $settings.smooth)
                            if mode == .bucket {
                                Toggle("Soft bucket edges", isOn: $settings.softBucket)
                                if settings.softBucket {
                                    slider("Feather", $settings.edgeFeather, 1...32)
                                }
                            } else {
                                slider("Feather", $settings.edgeFeather, 0...32)
                            }
                        }
                    }
                    if mode != .replace {
                        Toggle("Live preview", isOn: $settings.live)
                    }
                }
                .font(.subheadline)
                .padding()
                .background(
                    MirrorShadeTheme.panel,
                    in: RoundedRectangle(cornerRadius: 16)
                )
            }
        }
        .padding()
        .foregroundStyle(MirrorShadeTheme.text)
        .background(MirrorShadeTheme.background)
        .tint(MirrorShadeTheme.highlight)
        .sensoryFeedback(.selection, trigger: mode)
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
                        if !selection.insert(frame.id).inserted {
                            selection.remove(frame.id)
                        }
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
                Text("Bitte wählen").tag(nil as UUID?)
                ForEach(tags) { Text($0.name).tag(Optional($0.id)) }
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
        VStack(spacing: 0) {
            HStack {
                Text(label)
                Spacer()
                if range.upperBound <= 1 {
                    Text(
                        value.wrappedValue,
                        format: .percent.precision(.fractionLength(0))
                    )
                } else {
                    Text(Int(value.wrappedValue), format: .number)
                }
            }
            Slider(
                value: value,
                in: range,
                step: range.upperBound <= 1 ? 0.01 : 1
            ) { Text(label) }
        }
    }
}
