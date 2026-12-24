import SwiftUI

struct ToolDock: View {
    @Bindable var model: EditorViewModel
    private let palette: [Color] = [
        .white, Color(white: 0.75), Color(white: 0.45), .black,
        Color(red: 0.85, green: 0.15, blue: 0.15), .orange, .yellow,
        .green, .cyan, .blue, .purple,
        Color(red: 0.95, green: 0.75, blue: 0.60),
    ]

    var body: some View {
        VStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    toolChip(
                        icon: "hand.draw.fill",
                        label: "Bewegen",
                        selected: model.handMode
                    ) {
                        model.selectHand()
                    }
                    toolChip(
                        icon: BrushKind.fill.icon,
                        label: BrushKind.fill.rawValue,
                        selected: !model.handMode && model.brush == .fill
                    ) { model.selectBrush(.fill) }
                    .accessibilityHint(
                        "Choose a fill mode and adjust settings."
                    )
                    .simultaneousGesture(
                        LongPressGesture().onEnded { _ in
                            model.selectBrush(.fill)
                            model.showFill = true
                        }
                    )
                    Button {
                        model.selectBrush(.fill)
                        model.showFill = true
                    } label: {
                        Image(systemName: "chevron.down.circle").frame(
                            width: 44,
                            height: 46
                        )
                    }.accessibilityLabel("Fill tools")
                    ForEach(BrushKind.allCases.filter { $0 != .fill }) { kind in
                        toolChip(
                            icon: kind.icon,
                            label: kind.rawValue,
                            selected: !model.handMode && model.brush == kind
                        ) {
                            model.selectBrush(kind)
                        }
                    }
                    toolChip(
                        icon: "photo.on.rectangle.angled",
                        label: "Referenz",
                        selected: model.referenceImage != nil
                            && model.referenceVisible
                    ) {
                        model.showReference = true
                    }
                    toolChip(
                        icon: "film",
                        label: "Frames",
                        selected: model.showTimeline
                    ) {
                        withAnimation { model.showTimeline.toggle() }
                    }
                }
            }

            if model.handMode {
                MovementControls(model: model)
            } else if model.brush == .fill {
                FillControls(model: model)
            } else {
                HStack(spacing: 8) {
                    Text("Größe").font(.system(size: 12)).frame(
                        width: 44,
                        alignment: .leading
                    )
                    Slider(value: $model.brushSize, in: 1...160)
                    Text("\(Int(model.brushSize))").font(
                        .system(size: 12).monospacedDigit()
                    )
                    .frame(width: 34, alignment: .trailing)
                    Button {
                        withAnimation { model.showBrushPanel.toggle() }
                    } label: {
                        Image(
                            systemName: model.showBrushPanel
                                ? "chevron.down" : "slider.horizontal.3"
                        )
                        .frame(width: 32, height: 32)
                        .background(
                            MirrorShadeTheme.button,
                            in: RoundedRectangle(cornerRadius: 9)
                        )
                    }
                }

                if model.showBrushPanel {
                    sliderRow(
                        "Deckkraft",
                        value: $model.opacity
                    )
                    sliderRow(
                        "Härte",
                        value: $model.hardness
                    )
                    HStack(spacing: 8) {
                        Text("Druck / Tempo").font(.system(size: 12))
                            .frame(width: 82, alignment: .leading)
                        ProgressView(value: min(max(model.lastPressure, 0), 1))
                        Text(
                            model.lastPressure,
                            format: .percent.precision(.fractionLength(0))
                                .rounded(rule: .towardZero)
                        )
                        .font(.system(size: 12).monospacedDigit())
                        .frame(width: 44, alignment: .trailing)
                    }
                }

            }
            if !model.handMode {
                HStack(spacing: 7) {
                    ColorPicker(
                        "Drawing color",
                        selection: $model.selectedColor,
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .frame(width: 34, height: 34)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(Array(palette.enumerated()), id: \.offset) {
                                _,
                                color in
                                Button {
                                    model.selectedColor = color
                                } label: {
                                    Circle().fill(color)
                                        .frame(width: 30, height: 30)
                                        .accessibilityLabel("Select color")
                                        .accessibilityValue(
                                            Text(verbatim: color.hexString)
                                        )
                                        .overlay(
                                            Circle().stroke(
                                                Color.white.opacity(0.35)
                                            )
                                        )
                                }
                            }
                        }
                    }
                    Button("Schatten") {
                        model.selectShadow()
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 8).frame(minHeight: 38)
                    .background(MirrorShadeTheme.button, in: Capsule())
                    Button("Licht") {
                        model.selectLight()
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 8).frame(minHeight: 38)
                    .background(MirrorShadeTheme.button, in: Capsule())
                }
            }
        }
        .padding(8)
        .background(
            MirrorShadeTheme.panel,
            in: RoundedRectangle(cornerRadius: 16)
        )
    }

    private func toolChip(
        icon: String,
        label: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 16))
                Text(LocalizedStringKey(label)).font(.caption.weight(.semibold))
                    .fixedSize()
            }
            .padding(.horizontal, 9)
            .frame(minWidth: 62, minHeight: 46)
            .foregroundStyle(
                selected ? MirrorShadeTheme.background : MirrorShadeTheme.text
            )
            .background(
                selected ? MirrorShadeTheme.highlight : MirrorShadeTheme.button,
                in: RoundedRectangle(cornerRadius: 11)
            )
        }
    }

    private func sliderRow(
        _ title: String,
        value: Binding<Double>
    ) -> some View {
        HStack(spacing: 8) {
            Text(LocalizedStringKey(title)).font(.caption).fixedSize().frame(
                minWidth: 62,
                alignment: .leading
            )
            Slider(value: value, in: 0.05...1)
            Text(
                value.wrappedValue,
                format: .percent.precision(.fractionLength(0)).rounded(
                    rule: .towardZero
                )
            )
            .font(.system(size: 12).monospacedDigit())
            .frame(width: 44, alignment: .trailing)
        }
    }
}
