import SwiftUI

struct EditorCanvas: View {
    let model: EditorViewModel

    var body: some View {
        GeometryReader { geo in
            let scale = min(
                geo.size.width / CGFloat(model.canvasWidth),
                geo.size.height / CGFloat(model.canvasHeight)
            )
            let size = CGSize(
                width: CGFloat(model.canvasWidth) * scale,
                height: CGFloat(model.canvasHeight) * scale
            )

            ZStack {
                if model.whiteBackground {
                    Color.white
                } else {
                    Checkerboard()
                }
                if model.referenceVisible, let image = model.referenceImage,
                    !model.referenceOverDrawing
                {
                    referenceLayer(image, size: size)
                }
                let scene = model.canvasScene
                Canvas { context, canvasSize in
                    scene.draw(in: context, size: canvasSize)
                }
                if model.referenceVisible, let image = model.referenceImage,
                    model.referenceOverDrawing
                {
                    referenceLayer(image, size: size)
                }
                if let hover = model.hoverPoint, !model.referenceEditMode,
                    !model.handMode
                {
                    let diameter = max(
                        4,
                        model.brushSize / Double(model.canvasWidth) * size.width
                    )
                    Circle()
                        .stroke(
                            MirrorShadeTheme.accent.opacity(0.8),
                            lineWidth: 1.5
                        )
                        .frame(width: diameter, height: diameter)
                        .offset(
                            x: (hover.x - 0.5) * size.width,
                            y: (hover.y - 0.5) * size.height
                        )
                        .allowsHitTesting(false)
                }
                TouchCaptureView(
                    onTouch: { touch in model.handleTouch(touch, size: size) },
                    onMultiTouch: model.beginMultiTouch,
                    onHover: { model.updateHover($0, size: size) },
                    onPencilDoubleTap: { model.toggleEraserWithPencil() }
                )
                .frame(width: size.width, height: size.height)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(MirrorShadeTheme.divider, lineWidth: 1)
                if model.mirrorMode
                    || (model.brush == .fill && model.fill.mode == .mirror)
                {
                    let horizontalAxis =
                        model.brush == .fill && model.fill.vertical
                    Rectangle().fill(MirrorShadeTheme.accent.opacity(0.5))
                        .frame(
                            width: horizontalAxis ? size.width : 1,
                            height: horizontalAxis ? 1 : size.height
                        )
                }
            }
            .overlay {
                if model.referenceEditMode {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(
                            MirrorShadeTheme.accent,
                            style: StrokeStyle(lineWidth: 2, dash: [7, 5])
                        )
                }
            }
            .scaleEffect(model.zoom)
            .offset(model.panOffset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .simultaneousGesture(zoomGesture())
            .simultaneousGesture(rotateGesture())
            .overlay(alignment: .top) {
                if model.referenceEditMode {
                    HStack(spacing: 8) {
                        Label(
                            "Referenz: ziehen, Pinch, drehen",
                            systemImage: "photo.on.rectangle.angled"
                        )
                        .font(.system(size: 11, weight: .bold))
                        Button("Fertig") { model.referenceEditMode = false }
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 8).frame(height: 24)
                            .background(MirrorShadeTheme.accent, in: Capsule())
                    }
                    .padding(.horizontal, 10).frame(height: 32)
                    .background(Color.black.opacity(0.65), in: Capsule())
                    .padding(6)
                }
            }
            .overlay(
                alignment: model.handMode && model.moveCharacter
                    ? .topTrailing : .bottomTrailing
            ) {
                Button {
                    withAnimation {
                        model.resetZoom()
                    }
                } label: {
                    Label {
                        Text(
                            model.zoom,
                            format: .percent.precision(.fractionLength(0))
                                .rounded(rule: .towardZero)
                        )
                    } icon: {
                        Image(systemName: "magnifyingglass")
                    }
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .padding(.horizontal, 8).frame(height: 26)
                    .background(Color.black.opacity(0.55), in: Capsule())
                }
                .padding(6)
            }
            .overlay(alignment: .topLeading) {
                if model.isPlaying {
                    Label(
                        "\(model.selectedTag?.name ?? "Alle") · Frame \(model.playbackIndex + 1) · \(Int(model.effectiveFPS)) FPS",
                        systemImage: "play.fill"
                    )
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 8).frame(height: 26)
                    .background(
                        MirrorShadeTheme.accent.opacity(0.8),
                        in: Capsule()
                    )
                    .padding(6)
                }
            }
        }
    }

    private func referenceLayer(_ image: UIImage, size: CGSize) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: size.width, height: size.height)
            .scaleEffect(model.referenceTransform.scale)
            .rotationEffect(.degrees(model.referenceTransform.rotation))
            .offset(
                x: model.referenceTransform.offsetX * size.width,
                y: model.referenceTransform.offsetY * size.height
            )
            .opacity(model.referenceOpacity)
            .allowsHitTesting(false)
    }

    private func zoomGesture() -> some Gesture {
        MagnifyGesture()
            .onChanged { model.magnify($0.magnification) }
            .onEnded { _ in model.finishZoom() }
    }

    private func rotateGesture() -> some Gesture {
        RotateGesture()
            .onChanged { model.rotateReference($0.rotation.degrees) }
            .onEnded { _ in model.gestureBaseReferenceRotation = nil }
    }
}
