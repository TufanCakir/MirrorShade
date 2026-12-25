import SwiftUI

struct CanvasScene {
    let side: CanvasSide
    let visibleLayers: Set<LayerKind>
    let movingLayers: Set<LayerKind>
    let translation: CGSize
    let strokes: [Stroke]
    let previous: [Stroke]
    let showBack: Bool
    let preview: Stroke?
    let draft: [CGPoint]
    let fill: FillSettings
    let mirrorMode: Bool
    let zoom: CGFloat

    func draw(in context: GraphicsContext, size: CGSize) {
        if showBack {
            for stroke in strokes where stroke.side == side.other {
                CanvasRenderer.render(
                    stroke,
                    in: context,
                    size: size,
                    extraOpacity: 0.16
                )
            }
        }
        for stroke in previous where stroke.side == side {
            CanvasRenderer.render(
                stroke,
                in: context,
                size: size,
                extraOpacity: 0.18
            )
        }
        for layer in LayerKind.allCases where visibleLayers.contains(layer) {
            var drawing = context
            if movingLayers.contains(layer) {
                drawing.translateBy(
                    x: translation.width * size.width,
                    y: translation.height * size.height
                )
            }
            for stroke in strokes
            where stroke.side == side && stroke.layer == layer {
                CanvasRenderer.render(stroke, in: drawing, size: size)
            }
        }
        drawDraft(context, size)
        if let preview {
            CanvasRenderer.render(preview, in: context, size: size)
            if mirrorMode {
                var mirrored = preview
                mirrored.points = preview.points.map {
                    CGPoint(x: 1 - $0.x, y: $0.y)
                }
                CanvasRenderer.render(mirrored, in: context, size: size)
            }
        }
    }

    private func drawDraft(_ context: GraphicsContext, _ size: CGSize) {
        guard !draft.isEmpty else { return }
        let vertices = draft.map {
            CGPoint(x: $0.x * size.width, y: $0.y * size.height)
        }
        var path = Path()
        path.addLines(vertices)
        if fill.mode.path { path.closeSubpath() }
        context.stroke(
            path,
            with: .color(MirrorShadeTheme.highlight),
            lineWidth: 1.5 / zoom
        )
        if (mirrorMode || fill.mode == .mirror) && (fill.mode.path || fill.mode == .reshape) {
            var reflected = context
            reflected.translateBy(
                x: fill.vertical ? 0 : size.width,
                y: fill.vertical ? size.height : 0
            )
            reflected.scaleBy(
                x: fill.vertical ? 1 : -1,
                y: fill.vertical ? -1 : 1
            )
            reflected.stroke(
                path,
                with: .color(MirrorShadeTheme.highlight),
                lineWidth: 1.5 / zoom
            )
        }
        if fill.mode == .polygon || fill.mode == .gradient {
            for (i, p) in vertices.enumerated() {
                let radius = (i == 0 ? 6.0 : 4.0) / zoom
                context.fill(
                    Path(
                        ellipseIn: CGRect(
                            x: p.x - radius,
                            y: p.y - radius,
                            width: radius * 2,
                            height: radius * 2
                        )
                    ),
                    with: .color(
                        i == 0
                            ? MirrorShadeTheme.highlight : MirrorShadeTheme.text
                    )
                )
            }
        }
    }
}
