import SwiftUI
import UIKit

struct EditorCanvas: View {
    let model: EditorViewModel

    private let outline = RoundedRectangle(cornerRadius: 6)

    var body: some View {
        GeometryReader { geo in
            let width = CGFloat(max(1, model.canvasWidth))
            let height = CGFloat(max(1, model.canvasHeight))
            let scale = min(geo.size.width / width, geo.size.height / height)
            let size = CGSize(width: width * scale, height: height * scale)

            surface(size, scale: scale)
                .scaleEffect(model.zoom)
                .offset(model.panOffset)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .contentShape(Rectangle())
                .simultaneousGesture(zoomGesture)
                .simultaneousGesture(rotationGesture)
                .overlay(alignment: .top) { statusBar }
                .overlay(alignment: zoomAlignment) { zoomButton }
        }
    }

    private func surface(_ size: CGSize, scale: CGFloat) -> some View {
        let scene = model.canvasScene
        return ZStack {
            if model.whiteBackground { Color.white } else { Checkerboard() }

            Canvas { context, bounds in
                scene.draw(in: context, size: bounds)
            }
            .zIndex(1)

            if model.referenceVisible, let image = model.referenceImage {
                reference(image, size: size)
                    .zIndex(model.referenceOverDrawing ? 2 : 0.5)
            }

            if let point = model.hoverPoint, !model.referenceEditMode,
                !model.tiles.active,
                !model.handMode
            {
                let diameter = max(4, CGFloat(model.brushSize) * scale)
                Circle()
                    .stroke(
                        MirrorShadeTheme.accent.opacity(0.8),
                        lineWidth: 1.5
                    )
                    .frame(width: diameter, height: diameter)
                    .position(x: point.x * size.width, y: point.y * size.height)
                    .allowsHitTesting(false)
                    .zIndex(3)
            }

            if model.tiles.active && !model.isPlaying {
                TileGrid(model: model)
                    .frame(width: size.width, height: size.height)
                    .allowsHitTesting(false)
                    .zIndex(3)
            }

            TouchCaptureView(
                onTouch: { model.handleTouch($0, size: size) },
                onMultiTouch: model.beginMultiTouch,
                onHover: { model.updateHover($0, size: size) },
                onPencilDoubleTap: { model.toggleEraserWithPencil() }
            )
            .frame(width: size.width, height: size.height)
            .zIndex(4)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(outline)
        .overlay { guides(size).allowsHitTesting(false) }
    }

    private func reference(_ image: UIImage, size: CGSize) -> some View {
        let t = model.referenceTransform
        return Image(uiImage: image)
            .resizable().scaledToFill()
            .frame(width: size.width, height: size.height)
            .scaleEffect(t.scale)
            .rotationEffect(.degrees(t.rotation))
            .offset(x: t.offsetX * size.width, y: t.offsetY * size.height)
            .opacity(model.referenceOpacity)
            .allowsHitTesting(false)
    }

    private func guides(_ size: CGSize) -> some View {
        let filling = model.brush == .fill
        let mode: DrawingSymmetry =
            filling
            ? (model.fill.vertical ? .horizontal : .vertical) : model.symmetry
        return ZStack {
            outline.stroke(MirrorShadeTheme.divider, lineWidth: 1)
            if model.mirrorMode || (filling && model.fill.mode == .mirror) {
                Path { path in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    if mode == .vertical || mode == .both {
                        path.move(to: CGPoint(x: center.x, y: 0))
                        path.addLine(to: CGPoint(x: center.x, y: size.height))
                    }
                    if mode == .horizontal || mode == .both {
                        path.move(to: CGPoint(x: 0, y: center.y))
                        path.addLine(to: CGPoint(x: size.width, y: center.y))
                    }
                    if case .radial(let count) = mode {
                        let radius = hypot(center.x, center.y)
                        for i in 0..<count {
                            let angle = CGFloat(i) * 2 * .pi / CGFloat(count)
                            path.move(to: center)
                            path.addLine(
                                to: CGPoint(
                                    x: center.x + radius * sin(angle),
                                    y: center.y - radius * cos(angle)
                                )
                            )
                        }
                    }
                }
                .stroke(MirrorShadeTheme.accent.opacity(0.5), lineWidth: 1)
                .clipped()
            }
            if model.referenceEditMode {
                outline.stroke(
                    MirrorShadeTheme.accent,
                    style: StrokeStyle(lineWidth: 2, dash: [7, 5])
                )
            }
        }
    }

    private var zoomAlignment: Alignment {
        model.handMode && model.moveCharacter && !model.referenceEditMode
            && !model.isPlaying
            ? .topTrailing : .bottomTrailing
    }

    private var zoomButton: some View {
        Button {
            withAnimation { model.resetZoom() }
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
            .capsuleStyle()
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Reset zoom")
        .help("Reset zoom")
        .padding(.horizontal, 6)
    }

    @ViewBuilder private var statusBar: some View {
        if model.referenceEditMode {
            HStack(spacing: 6) {
                ViewThatFits(in: .horizontal) {
                    Label(
                        "Reference: drag, pinch, rotate",
                        systemImage: "photo"
                    )
                    Image(systemName: "photo").accessibilityLabel(
                        "Reference image"
                    )
                }
                Button("Done") { model.referenceEditMode = false }
                    .buttonStyle(.borderedProminent)
                    .tint(MirrorShadeTheme.accent)
                    .controlSize(.small)
            }
            .capsuleStyle()
            .padding(6)
        } else if model.isPlaying {
            let name =
                model.selectedTag?.displayName(model.appLanguage)
                ?? model.localizedName("All frames")
            HStack(spacing: 5) {
                Image(systemName: "play.fill")
                Text(verbatim: name).lineLimit(1).layoutPriority(-1)
                Text(
                    "Frame \(model.playbackIndex + 1) · \(Int(model.effectiveFPS)) FPS"
                )
                .fixedSize()
            }
            .capsuleStyle()
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .allowsHitTesting(false)
        }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { model.magnify($0.magnification) }
            .onEnded { _ in model.finishZoom() }
    }

    private var rotationGesture: some Gesture {
        RotateGesture()
            .onChanged { model.rotateReference($0.rotation.degrees) }
            .onEnded { _ in model.gestureBaseReferenceRotation = nil }
    }
}

extension View {
    fileprivate func capsuleStyle() -> some View {
        font(.caption2.bold().monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.black.opacity(0.65), in: Capsule())
    }
}
